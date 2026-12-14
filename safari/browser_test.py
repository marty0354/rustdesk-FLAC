import http.server,threading,json,socket,time,os
from playwright.sync_api import sync_playwright
d={}
class HTTP(http.server.BaseHTTPRequestHandler):
 def log_message(self,*a): pass
 def do_GET(self):
  self.send_response(200);self.send_header('Content-Type','text/html; charset=utf-8');self.end_headers();self.wfile.write(open('safari/index.html','rb').read())
 def do_POST(self):
  data=self.rfile.read(int(self.headers.get('Content-Length',0))).decode()
  r=''
  if self.path=='/ice':r=open('/tmp/mini-ice.json').read()
  if self.path=='/offer':d['offer']=data;r='1'
  if self.path=='/pending' and 'offer' in d:r=json.dumps({'id':1,'sdp':d['offer'],'ip':'test'})
  if self.path=='/answer':d['answer']=data
  if self.path=='/result':r=d.get('answer','')
  if self.path=='/input':print(data,flush=True);d.setdefault('input',[]).append(json.loads(data)['kind'])
  self.send_response(200);self.end_headers();self.wfile.write(r.encode())
server=http.server.ThreadingHTTPServer(('0.0.0.0',0),HTTP)
threading.Thread(target=server.serve_forever,daemon=True).start()
port=server.server_address[1]
with sync_playwright() as p:
 b=p.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox','--disable-dev-shm-usage','--no-proxy-server','--use-fake-ui-for-media-stream','--use-fake-device-for-media-stream'])
 a=b.new_page();c=b.new_page()
 for page in (a,c):
  page.on("pageerror",lambda e:print('error',e,flush=True));page.set_default_timeout(26000)
 a.goto(f'http://127.0.0.1:{port}/#secret!http://host')
 a.evaluate("""navigator.mediaDevices.getDisplayMedia=async()=>{let x=document.createElement("canvas");x.width=800;x.height=450;let g=x.getContext("2d");setInterval(()=>{g.fillStyle='navy';g.fillRect(0,0,800,450);g.fillStyle='white';g.fillText(Date.now(),200,200)},100);let s=x.captureStream(10);s.getVideoTracks()[0].getSettings=()=>({displaySurface:"monitor"});let ac=new AudioContext(),o=ac.createOscillator(),dst=ac.createMediaStreamDestination();o.connect(dst);o.start();s.addTrack(dst.stream.getAudioTracks()[0]);window.xx=[x,ac,o];return s}""")
 ip=socket.gethostbyname(socket.gethostname())
 c.goto(f'http://{ip}:{port}');c.click('#go')
 try:
  a.wait_for_selector('#pin:visible')
  print('PIN',a.inner_text('#pin'),c.inner_text('#pin'),flush=True)
  a.check('#control');a.click('#go');c.wait_for_selector('nav:visible');c.click('#sound');c.click('video');c.keyboard.press('a');c.wait_for_timeout(700)
  print(c.evaluate('[video.videoWidth,video.videoHeight,video.muted,pc.connectionState,enabled]'),flush=True)
  assert {'down','up','keydown','keyup'} <= set(d['input'])
  assert c.evaluate('video.videoWidth>0 && video.videoHeight>0 && !video.muted')
  stats=c.evaluate('async()=>Array.from((await pc.getStats()).values()).filter(x=>x.type==="inbound-rtp").map(x=>[x.kind,x.bytesReceived])')
  print('Received',stats)
  assert {k for k,v in stats if v>0}=={'audio','video'}
  for label in ['5 fps','Kun lyd','10 fps']:
   c.click('#fps');c.wait_for_function("document.querySelector('#fps').textContent==="+repr(label))
  c.click('#end');a.wait_for_timeout(500)
 finally:
  print(a.locator('body').inner_text(),c.locator('body').inner_text())
 b.close()
