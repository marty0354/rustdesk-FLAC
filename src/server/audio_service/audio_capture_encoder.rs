#[cfg(not(any(target_os = "windows", target_os = "macos")))]
use super::super::AudioEncoder;
use super::{
    CaptureEncoderConfig, CaptureEncoderContext, CapturePcmReceiver, CapturePcmStats,
    CAPTURE_PCM_QUEUE_PACKETS,
};
#[cfg(not(any(target_os = "windows", target_os = "macos")))]
use super::send_f32;
use hbb_common::log;
use magnum_opus::Channels;
use std::{
    sync::atomic::Ordering,
    time::{Duration, Instant},
};

const CAPTURE_DECLICK_MS: usize = 5;
const CAPTURE_PACKET_MS: usize = 10;
const MILLISECONDS_PER_SECOND: usize = 1_000;
const MAX_ENCODE_CHANNELS: usize = Channels::Stereo as usize;
const CAPTURE_STATS_LOG_INTERVAL: Duration = Duration::from_secs(5);

struct CaptureEncoderState {
    channels: usize,
    expected_sequence: usize,
    fade_frames: usize,
    last_frame: [f32; MAX_ENCODE_CHANNELS],
    reporter: CaptureStatsReporter,
}

impl CaptureEncoderState {
    fn new(sample_rate: u32, channels: Channels) -> Self {
        // The encoder has already validated the supported Opus rate and channel count.
        let fade_frames = sample_rate as usize * CAPTURE_DECLICK_MS / MILLISECONDS_PER_SECOND;
        Self {
            channels: channels as usize,
            expected_sequence: 0,
            fade_frames,
            last_frame: [0.0; MAX_ENCODE_CHANNELS],
            reporter: CaptureStatsReporter::new(),
        }
    }

    fn next_packet(&mut self, receiver: &CapturePcmReceiver) -> Option<Vec<f32>> {
        self.reporter.pending.add(receiver.take_stats());
        self.reporter.report(false);
        let (sequence, mut packet) = receiver.pop_packet()?;
        self.smooth_packet(sequence, &mut packet);
        Some(packet)
    }

    fn smooth_packet(&mut self, sequence: usize, packet: &mut [f32]) {
        if sequence != self.expected_sequence {
            // Capture packets contain 10 ms of PCM, so the transition fits in this packet.
            for (index, frame) in packet
                .chunks_exact_mut(self.channels)
                .take(self.fade_frames)
                .enumerate()
            {
                let weight = (index + 1) as f32 / self.fade_frames as f32;
                for (channel, sample) in frame.iter_mut().enumerate() {
                    *sample = self.last_frame[channel] * (1.0 - weight) + *sample * weight;
                }
            }
        }
        self.expected_sequence = sequence.wrapping_add(1);
        if let Some(frame) = packet.chunks_exact(self.channels).next_back() {
            self.last_frame[..self.channels].copy_from_slice(frame);
        }
    }
}

struct CaptureStatsReporter {
    pending: CapturePcmStats,
    last_report: Instant,
}

impl CaptureStatsReporter {
    fn new() -> Self {
        Self {
            pending: Default::default(),
            last_report: Instant::now(),
        }
    }

    fn report(&mut self, force: bool) {
        if self.pending.is_empty() {
            return;
        }
        if !force && self.last_report.elapsed() < CAPTURE_STATS_LOG_INTERVAL {
            return;
        }
        let stats = std::mem::take(&mut self.pending);
        log::trace!(
            "Audio capture PCM handoff stats: observed_max_queued_packets={}, approx_queued_audio_ms={}, capacity_packets={}",
            stats.max_queued_packets,
            stats.max_queued_packets.saturating_mul(CAPTURE_PACKET_MS),
            CAPTURE_PCM_QUEUE_PACKETS
        );
        if !stats.loss.is_empty() {
            log::warn!(
                "Audio capture PCM handoff loss: dropped={}, contention_dropped={}, oversized={}, recycle_failures={}",
                stats.loss.dropped,
                stats.loss.contention_dropped,
                stats.loss.oversized,
                stats.loss.recycle_failures
            );
        }
        self.last_report = Instant::now();
    }
}

pub(super) fn run_capture_encoder(context: CaptureEncoderContext, config: CaptureEncoderConfig) {
    #[cfg(not(any(target_os = "windows", target_os = "macos")))]
    let mut encoder = AudioEncoder::new(context.encoder);
    #[cfg(any(target_os = "windows", target_os = "macos"))]
    let (mode, mut opus) = {
        use magnum_opus::{Application, Bitrate, Encoder};
        let mode = hbb_common::config::LocalConfig::get_option("lab-audio-codec");
        let mode = if mode.is_empty() { "flac16".to_owned() } else { mode };
        let opus = if mode.starts_with("opus") {
            match Encoder::new(config.sample_rate, config.encode_channel, Application::LowDelay).and_then(|mut e| {
                let kbps = mode[4..].parse::<i32>().unwrap_or(256).clamp(128,512);
                e.set_bitrate(Bitrate::Bits(kbps * 1000))?;
                e.set_vbr(false)?;
                Ok(e)
            }) { Ok(e) => Some(e), Err(e) => { log::error!("Lab Opus init failed: {e:?}"); None } }
        } else { None };
        log::info!("Audio lab sender: {mode}, {} Hz, {} channels", config.sample_rate, config.encode_channel as usize);
        (mode, opus)
    };
    #[cfg(any(target_os = "windows", target_os = "macos"))]
    let mut meter = (Instant::now(), 0usize);
    #[cfg(any(target_os = "windows", target_os = "macos"))]
    let burst = hbb_common::config::LocalConfig::get_option("lab-audio-burst") == "100" && mode.starts_with("opus");
    #[cfg(any(target_os = "windows", target_os = "macos"))]
    let (mut batch, mut batch_count) = (Vec::<u8>::new(), 0usize);
    let mut state = CaptureEncoderState::new(config.sample_rate, config.encode_channel);
    loop {
        while let Some(packet) = state.next_packet(&context.receiver) {
            #[cfg(not(any(target_os = "windows", target_os = "macos")))]
            send_f32(&packet, &mut encoder, &context.service);
            #[cfg(any(target_os = "windows", target_os = "macos"))]
            match match mode.as_str() {
                "flac24" => crate::flac_audio::encode_bits(&packet, config.encode_channel as usize, 24),
                "pcm16" => crate::flac_audio::pcm_encode(&packet, config.encode_channel as usize, 16),
                "pcm24" => crate::flac_audio::pcm_encode(&packet, config.encode_channel as usize, 24),
                "pcm32f" => crate::flac_audio::pcm_encode(&packet, config.encode_channel as usize, 32),
                m if m.starts_with("opus") => opus.as_mut().ok_or_else(|| "Opus not initialized".to_owned()).and_then(|e| e.encode_vec_float(&packet, 1276).map_err(|e| format!("{e:?}"))),
                _ => crate::flac_audio::encode(&packet, config.encode_channel as usize),
            } {
                Ok(data) => {
                    meter.1 += data.len();
                    if meter.0.elapsed() >= Duration::from_secs(5) {
                        log::info!("Audio lab sender: {mode}, payload {:.1} kbps", meter.1 as f64 * 0.008 / meter.0.elapsed().as_secs_f64());
                        meter = (Instant::now(), 0);
                    }
                    let data = if burst {
                        if batch_count == 0 { batch.extend_from_slice(b"RDBST03!"); }
                        batch.extend_from_slice(&(data.len() as u16).to_le_bytes());
                        batch.extend_from_slice(&data);
                        batch_count += 1;
                        if batch_count < 10 {
                            context.receiver.recycle(packet);
                            continue;
                        }
                        batch_count = 0;
                        std::mem::take(&mut batch)
                    } else { data };
                    let mut msg = super::super::Message::new();
                    msg.set_audio_frame(super::super::AudioFrame {
                        data: data.into(),
                        ..Default::default()
                    });
                    context.service.send(msg);
                }
                Err(error) => log::trace!("Audio lab encode failed: {error}"),
            }
            context.receiver.recycle(packet);
        }
        if context.stop.load(Ordering::Acquire) && context.receiver.is_empty() {
            state.reporter.pending.add(context.receiver.take_stats());
            state.reporter.report(true);
            return;
        }
        std::thread::park_timeout(CAPTURE_STATS_LOG_INTERVAL);
    }
}

#[cfg(test)]
#[path = "audio_capture_encoder_tests.rs"]
mod tests;
