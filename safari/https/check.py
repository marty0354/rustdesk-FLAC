from playwright.sync_api import sync_playwright
with sync_playwright() as p:
 b=p.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--disable-dev-shm-usage','--no-proxy-server','--host-resolver-rules=MAP mini.test.ts.net 127.0.0.1'])
 a=b.new_page();c=b.new_page(ignore_https_errors=True)
 for page in (a,c):
  page.on("pageerror",lambda e:print("error",e));page.set_default_timeout(18000)
 a.goto(open('/tmp/url').read())
 a.evaluate("""navigator.mediaDevices.getDisplayMedia=async()=>{let x=document.createElement("canvas");x.width=800;x.height=450;let g=x.getContext("2d");setInterval(()=>{g.fillStyle='navy';g.fillRect(0,0,800,450);g.fillStyle='white';g.fillText(Date.now(),200,200)},100);let s=x.captureStream(10);s.getVideoTracks()[0].getSettings=()=>({displaySurface:"monitor"});let ac=new AudioContext(),o=ac.createOscillator(),dst=ac.createMediaStreamDestination();o.connect(dst);o.start();s.addTrack(dst.stream.getAudioTracks()[0]);window.xx=[x,ac,o];return s}""")
 a.wait_for_selector('#pin:visible')
 c.goto("https://mini.test.ts.net:8443")
 c.fill('#key',a.inner_text('#pin'));c.click('#go')
 a.wait_for_selector('#perm:visible');assert c.inner_text('#pin')==a.inner_text('#pin')
 a.check('#control');a.click('#go')
 try:
  c.wait_for_selector('nav:visible');c.click('#sound');c.wait_for_timeout(1500)
  print(c.evaluate('[video.videoWidth,video.currentTime,video.muted,video.webkitAudioDecodedByteCount]'))
  assert c.evaluate('video.videoWidth>0 && !video.muted && video.currentTime>0 && video.webkitAudioDecodedByteCount>0')
  c.click('#end');a.wait_for_selector('#setup:visible')
 finally:
  print(a.inner_text('#msg'),c.inner_text('#msg'))
