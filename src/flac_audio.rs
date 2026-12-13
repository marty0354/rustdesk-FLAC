//! Experimental packet-local FLAC for the desktop audio path.
//! Every packet is a complete independent FLAC stream: no codec history,
//! no external process, and no changes to the protobuf or relay server.
use flacenc::{component::BitRepr, error::Verify};

pub(crate) const RATE: u32 = 48_000;
const FRAMES: usize = 480;
const MAX_PACKET_BYTES: usize = 8192;

fn quantize(sample: f32) -> i32 {
    (sample * 32768.0).round().clamp(-32768.0, 32767.0) as i32
}

pub(crate) fn encode(input: &[f32], channels: usize) -> Result<Vec<u8>, String> {
    encode_bits(input, channels, 16)
}

pub(crate) fn encode_bits(input: &[f32], channels: usize, bits: usize) -> Result<Vec<u8>, String> {
    if ![16, 24].contains(&bits) || !(1..=2).contains(&channels) || input.len() != FRAMES * channels {
        return Err("Unexpected FLAC capture block length".into());
    }
    let scale = (1i64 << (bits - 1)) as f64;
    let pcm: Vec<i32> = input.iter().map(|&x| ((x as f64 * scale).round().clamp(-scale, scale - 1.0)) as i32).collect();
    let mut config = flacenc::config::Encoder::default();
    config.block_size = FRAMES;
    config.multithread = false;
    // Fast fixed prediction, no LPC coefficient search or stereo mode search.
    config.subframe_coding.use_lpc = false;
    config.subframe_coding.fixed.max_order = 2;
    config.stereo_coding.use_leftside = false;
    config.stereo_coding.use_rightside = false;
    config.stereo_coding.use_midside = false;
    let config = config.into_verified().map_err(|e| format!("{e:?}"))?;
    let source = flacenc::source::MemSource::from_samples(&pcm, channels, bits, RATE as usize);
    let stream = flacenc::encode_with_fixed_block_size(&config, source, FRAMES)
        .map_err(|e| format!("{e:?}"))?;
    let mut sink = flacenc::bitsink::ByteSink::new();
    stream.write(&mut sink).map_err(|_| "FLAC serialization failed".to_string())?;
    let bytes = sink.as_slice();
    if bytes.len() > MAX_PACKET_BYTES {
        return Err("Oversized FLAC packet".into());
    }
    Ok(bytes.to_vec())
}

pub(crate) fn decode(packet: &[u8], channels: usize, rate: u32, output: &mut [f32]) -> Result<usize, String> {
    if packet.len() > MAX_PACKET_BYTES || !(1..=2).contains(&channels) || rate != RATE
        || output.len() < FRAMES * channels || !packet.starts_with(b"fLaC") {
        return Err("Invalid FLAC packet or playback layout".into());
    }
    let mut reader = claxon::FlacReader::new(packet).map_err(|e| e.to_string())?;
    let info = reader.streaminfo();
    if info.sample_rate != RATE || ![16, 24].contains(&info.bits_per_sample) || info.channels != channels as u32
        || info.samples != Some(FRAMES as u64) || info.max_block_size as usize != FRAMES {
        return Err("Unexpected FLAC stream metadata".into());
    }
    let scale = (1i64 << (info.bits_per_sample - 1)) as f64;
    let count = FRAMES * channels;
    let mut samples = reader.samples();
    for slot in &mut output[..count] {
        let sample = samples.next().ok_or("Truncated FLAC block")?.map_err(|e| e.to_string())?;
        if (sample as f64) < -scale || (sample as f64) >= scale {
            return Err("Sample outside declared range".into());
        }
        *slot = (sample as f64 / scale) as f32;
    }
    if samples.next().is_some() {
        return Err("Extra FLAC samples".into());
    }
    Ok(FRAMES)
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn round_trip_exact_pcm() {
        for channels in [1, 2] {
            for mode in 0..3 {
                let input: Vec<f32> = (0..FRAMES * channels).map(|i| match mode {
                    0 => 0.0,
                    1 => ((i as f32 * 0.037).sin() * 0.95),
                    _ => (((i as u32).wrapping_mul(2654435761) >> 16) as i32 - 32768) as f32 / 32768.0,
                }).collect();
                let packet = encode(&input, channels).unwrap();
                let mut output = vec![0.0; input.len()];
                assert_eq!(decode(&packet, channels, RATE, &mut output).unwrap(), FRAMES);
                for (a, b) in input.iter().zip(output) {
                    assert_eq!(quantize(*a) as f32 / 32768.0, b);
                }
                assert!(decode(&packet[..packet.len()/2], channels, RATE, &mut vec![0.0; input.len()]).is_err());
            }
        }
    }
    #[test]
    fn invalid_input_is_rejected() {
        assert!(encode(&[0.0; 3], 2).is_err());
        assert!(decode(b"fLaC", 2, RATE, &mut [0.0; 960]).is_err());
    }
}

// Packet-local PCM with an explicit format marker. Little endian, interleaved.
pub(crate) const PCM_MAGIC: &[u8] = b"RDPCM02!";
pub(crate) fn pcm_encode(input: &[f32], channels: usize, bits: u8) -> Result<Vec<u8>, String> {
    if ![16,24,32].contains(&bits) || !(1..=2).contains(&channels) || input.len() != FRAMES * channels { return Err("Invalid PCM layout".into()); }
    let mut out = PCM_MAGIC.to_vec();
    out.push(bits);
    for &x in input {
        if bits == 32 { out.extend_from_slice(&x.to_le_bytes()); }
        else {
            let scale = (1i64 << (bits-1)) as f64;
            let q = (x as f64 * scale).round().clamp(-scale, scale-1.0) as i32;
            out.extend_from_slice(&q.to_le_bytes()[..bits as usize/8]);
        }
    }
    Ok(out)
}
pub(crate) fn pcm_decode(packet: &[u8], channels: usize, rate: u32, output: &mut [f32]) -> Result<usize, String> {
    let header = PCM_MAGIC.len();
    if !packet.starts_with(PCM_MAGIC) || packet.len() <= header || rate != RATE || !(1..=2).contains(&channels) { return Err("Invalid PCM header".into()); }
    let bits = packet[header];
    if ![16,24,32].contains(&bits) { return Err("Invalid PCM bit depth".into()); }
    let width = bits as usize / 8;
    let count = FRAMES * channels;
    if packet.len() != header+1+count*width || output.len()<count { return Err("Invalid PCM length".into()); }
    for (dst, b) in output[..count].iter_mut().zip(packet[header+1..].chunks_exact(width)) {
        *dst = match bits {
            16 => i16::from_le_bytes([b[0],b[1]]) as f32 / 32768.0,
            24 => (i32::from_le_bytes([0,b[0],b[1],b[2]]) >> 8) as f32 / 8388608.0,
            _ => { let x = f32::from_le_bytes([b[0],b[1],b[2],b[3]]); if x.is_finite() { x } else { 0.0 } }
        };
    }
    Ok(FRAMES)
}
#[cfg(test)]
#[test]
fn extra_formats_roundtrip() {
    let input: Vec<f32> = (0..960).map(|i| ((i as f32)*0.07).sin()*0.9).collect();
    for bits in [16,24,32] {
        let packet = pcm_encode(&input, 2, bits).unwrap();
        let mut out = vec![0.0;960];
        assert_eq!(pcm_decode(&packet,2,RATE,&mut out).unwrap(),480);
        let tolerance = if bits==16 { 1.0/32768.0 } else if bits==24 { 1.0/8388608.0 } else { 0.0 };
        assert!(input.iter().zip(out).all(|(a,b)| (*a-b).abs() <= tolerance));
    }
    let packet = encode_bits(&input,2,24).unwrap();
    let mut out = vec![0.0;960];
    assert_eq!(decode(&packet,2,RATE,&mut out).unwrap(),480);
    assert!(input.iter().zip(out).all(|(a,b)| (*a-b).abs() <= 1.0/8388608.0));
}
