//! Native macOS client bridge. No Flutter runtime.
#![allow(unused_variables)]
use std::{ffi::{c_char,CStr,CString},sync::{Arc,Mutex,RwLock}};
use base::message_proto::*;
use hbb_common::rendezvous_proto::ConnType;
use crate::{client::QualityStatus,ui_session_interface::{InvokeUiSession,Session,io_loop}};
type Frame = extern "C" fn(*const u8,usize,u32,u32,u32);
type Event = extern "C" fn(*const c_char,*const c_char);
#[derive(Clone,Default)]
struct Mini { frame: Option<Frame>, event: Option<Event>, origin: Arc<Mutex<(i32,i32)>> }
impl Mini { fn event(&self, kind:&str, text:&str) { if let (Some(cb),Ok(k),Ok(t))=(self.event,CString::new(kind),CString::new(text)) { cb(k.as_ptr(),t.as_ptr()); } } }
impl InvokeUiSession for Mini {
fn set_cursor_data(&self, cd: CursorData) {  }
fn set_cursor_id(&self, id: String) {  }
fn set_cursor_position(&self, cp: CursorPosition) {  }
fn set_display(&self, x: i32, y: i32, w: i32, h: i32, cursor_embedded: bool, scale: f64) { if let Ok(mut d) = self.origin.lock() { *d = (x,y); } }
fn switch_display(&self, display: &SwitchDisplay) {  }
fn set_peer_info(&self, peer_info: &PeerInfo) {  }
fn set_displays(&self, displays: &Vec<DisplayInfo>) {  }
fn set_platform_additions(&self, data: &str) {  }
fn on_connected(&self, conn_type: ConnType) { self.event("connected", "Tilkoblet"); }
fn update_privacy_mode(&self) {  }
fn set_permission(&self, name: &str, value: bool) {  }
fn close_success(&self) {  }
fn update_quality_status(&self, qs: QualityStatus) {  }
fn set_connection_type(&self, is_secured: bool, direct: bool, stream_type: &str) { self.event("transport", &format!("encrypted={is_secured}, direct={direct}, {stream_type}")); }
fn set_fingerprint(&self, fingerprint: String) {  }
fn job_error(&self, id: i32, err: String, file_num: i32) {  }
fn job_done(&self, id: i32, file_num: i32) {  }
fn clear_all_jobs(&self) {  }
fn new_message(&self, msg: String) {  }
fn update_transfer_list(&self) {  }
fn load_last_job(&self, cnt: i32, job_json: &str, auto_start: bool) {  }
fn update_folder_files(
        &self,
        id: i32,
        entries: &Vec<FileEntry>,
        path: String,
        is_local: bool,
        only_count: bool,
    ) {  }
fn confirm_delete_files(&self, id: i32, i: i32, name: String) {  }
fn override_file_confirm(
        &self,
        id: i32,
        file_num: i32,
        to: String,
        is_upload: bool,
        is_identical: bool,
    ) {  }
fn update_block_input_state(&self, on: bool) {  }
fn job_progress(&self, id: i32, file_num: i32, speed: f64, finished_size: f64) {  }
fn adapt_size(&self) {  }
fn on_rgba(&self, display: usize, rgba: &mut scrap::ImageRgb) { if let Some(cb) = self.frame { cb(rgba.raw.as_ptr(), rgba.raw.len(), rgba.w as u32, rgba.h as u32, display as u32); } }
fn msgbox(&self, msgtype: &str, title: &str, text: &str, link: &str, retry: bool) { self.event(msgtype, &format!("{} {}", title, text)); }
fn cancel_msgbox(&self, tag: &str) {  }
fn switch_back(&self, id: &str) {  }
fn portable_service_running(&self, running: bool) {  }
fn on_voice_call_started(&self) {  }
fn on_voice_call_closed(&self, reason: &str) {  }
fn on_voice_call_waiting(&self) {  }
fn on_voice_call_incoming(&self) {  }
fn get_rgba(&self, display: usize) -> *const u8 { std::ptr::null() }
fn next_rgba(&self, display: usize) {  }
fn set_multiple_windows_session(&self, sessions: Vec<WindowsSession>) {  }
fn set_current_display(&self, disp_idx: i32) {  }
fn update_record_status(&self, start: bool) {  }
fn printer_request(&self, id: i32, path: String) {  }
fn handle_screenshot_resp(&self, sid: String, msg: String) {  }
fn handle_terminal_response(&self, response: TerminalResponse) {  }
}
use std::sync::atomic::{AtomicBool, Ordering};
static VIDEO: AtomicBool = AtomicBool::new(true);
pub(crate) fn video_enabled() -> bool {
    VIDEO.load(Ordering::Relaxed)
}

#[no_mangle]
pub extern "C" fn mini_video(enabled: i32) {
    let enabled = enabled != 0;
    VIDEO.store(enabled, Ordering::Relaxed);
    with_session(|s| {
        let display = {
            let lc = s.lc.read().unwrap();
            let Some(pi) = &lc.peer_info else { return };
            if (pi.current_display as usize) < pi.displays.len() { pi.current_display } else { 0 }
        };
        // An empty set removes every display subscription on compatible hosts.
        s.capture_displays(vec![], vec![], if enabled { vec![display] } else { vec![] });
        if enabled { s.refresh_video(display); }
    });
}

static SESSION: Mutex<Option<Session<Mini>>> = Mutex::new(None);
fn with_session(f: impl FnOnce(&Session<Mini>)) { if let Ok(g)=SESSION.lock() { if let Some(s)=g.as_ref() { f(s); } } }
unsafe fn string(p:*const c_char)->String { if p.is_null(){String::new()}else{CStr::from_ptr(p).to_string_lossy().into_owned()} }
#[no_mangle]
pub unsafe extern "C" fn mini_connect(id:*const c_char,password:*const c_char,frame:Frame,event:Event)->i32 {
 let id=string(id); if id.trim().is_empty(){return 0;}
 let Ok(mut g)=SESSION.lock() else{return 0;}; if g.is_some(){return 0;}
 if !crate::common::global_init(){return 0;}
 let s=Session::<Mini>{password:string(password),ui_handler:Mini{frame:Some(frame),event:Some(event),..Default::default()},server_keyboard_enabled:Arc::new(RwLock::new(true)),..Default::default()};
 s.lc.write().unwrap().initialize(id,ConnType::DEFAULT_CONN,None,false,None,None,None, "");
 if !s.get_toggle_option("disable-clipboard".into()){s.toggle_option("disable-clipboard".into());}
 if s.get_toggle_option("enable-file-copy-paste".into()){s.toggle_option("enable-file-copy-paste".into());}
 *g=Some(s.clone());
 let round=s.connection_round_state.lock().unwrap().new_round();
 std::thread::spawn(move || {io_loop(s.clone(),round);
     *SESSION.lock().unwrap() = None;
     s.ui_handler.event("disconnected","Frakoblet");});
 1
}
#[no_mangle] pub extern "C" fn mini_close(){with_session(|s|s.close());}
#[no_mangle] pub extern "C" fn mini_reject_insecure(){with_session(|s|s.continue_insecure_connection(false));}
#[no_mangle] pub unsafe extern "C" fn mini_login(p:*const c_char){with_session(|s|s.login(String::new(),String::new(),string(p),false));}
#[no_mangle] pub unsafe extern "C" fn mini_2fa(p:*const c_char){with_session(|s|s.send2fa(string(p),false));}
#[no_mangle] pub extern "C" fn mini_fps(f:i32){with_session(|s|s.set_custom_fps(f.clamp(5,60)));}
#[no_mangle] pub extern "C" fn mini_audio(enabled:i32){with_session(|s|{if s.get_toggle_option("disable-audio".into())==(enabled!=0){s.toggle_option("disable-audio".into());}});}
#[no_mangle] pub extern "C" fn mini_mouse(kind:i32,button:i32,x:i32,y:i32,mods:u32){with_session(|s|{let (ox,oy)=*s.ui_handler.origin.lock().unwrap();let (x,y)=if kind==3{(x,y)}else{(x+ox,y+oy)};s.send_mouse(kind|(button<<3),x,y,mods&1!=0,mods&2!=0,mods&4!=0,mods&8!=0);});}
#[no_mangle] pub unsafe extern "C" fn mini_key(key:*const c_char,down:i32,mods:u32){with_session(|s|s.input_key(&string(key),down!=0,false,mods&1!=0,mods&2!=0,mods&4!=0,mods&8!=0));}
