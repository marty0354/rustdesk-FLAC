package main
import (
 "crypto/rand"
 "crypto/subtle"
 _ "embed"
 "encoding/base32"
 "encoding/json"
 "fmt"
 "net"
 "net/http"
 "strings"
 "sync"
 "time"
 "github.com/gorilla/websocket"
)
//go:embed index.html
var page string
type event struct{Kind,Code string; X,Y float64; Button,Delta int}
type peer struct{*websocket.Conn;mu sync.Mutex}
func(p *peer)send(t int,b []byte)error{
 p.mu.Lock();defer p.mu.Unlock()
 p.SetWriteDeadline(time.Now().Add(6*time.Second))
 return p.WriteMessage(t,b)
}
func(p *peer)message(s string){p.send(1,[]byte(s))}
func token(n int)string{b:=make([]byte,n);if _,err:=rand.Read(b);err!=nil{panic(err)};return base32.StdEncoding.WithPadding(base32.NoPadding).EncodeToString(b)}
var mu sync.Mutex
var host,viewer *peer
var localKey=token(20)
var pass string
var expiry time.Time
var allow bool
var misses int
func invite(){
 pass=token(10);expiry=time.Now().Add(10*time.Minute);misses=0
 host.message("code "+pass)
}
func leave(p *peer){
 mu.Lock();defer mu.Unlock()
 if p!=host && p!=viewer{return}
 release();allow=false;pass=""
 if viewer!=nil{viewer.Close();viewer=nil}
 if p==host{host=nil}else if host!=nil{host.message("gone");invite()}
}
func accept(p *peer,admin bool,key string)bool{
 mu.Lock();defer mu.Unlock()
 if admin{
  if host!=nil||subtle.ConstantTimeCompare([]byte(localKey),[]byte(key))!=1{return false}
  host=p;invite();return true
 }
 if host==nil||viewer!=nil||pass==""||time.Now().After(expiry)||misses>=12{return false}
 if subtle.ConstantTimeCompare([]byte(pass),[]byte(key))!=1{misses++;return false}
 viewer=p;pass="";allow=false
 pin:=token(4)
 host.message("ask "+pin);viewer.message("wait "+pin)
 return true
}
func serve(admin bool,local string)http.HandlerFunc{return func(w http.ResponseWriter,r *http.Request){
 w.Header().Set("Cache-Control","no-store")
 w.Header().Set("Referrer-Policy","no-referrer")
 w.Header().Set("X-Frame-Options","DENY")
 w.Header().Set("Content-Security-Policy","default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; media-src blob:; connect-src 'self' wss: ws://127.0.0.1:*; frame-ancestors 'none'; base-uri 'none'")
 if admin && r.Host!=local{http.Error(w,"Local only",403);return}
 if r.Method=="GET"&&r.URL.Path=="/"{w.Header().Set("Content-Type","text/html; charset=utf-8");fmt.Fprint(w,strings.Replace(page,"__HOST__",fmt.Sprint(admin),1));return}
 if r.URL.Path!="/session"{http.NotFound(w,r);return}
 up:=websocket.Upgrader{CheckOrigin:func(r *http.Request)bool{
  if admin{return r.Header.Get("Origin")=="http://"+local}
  origin:=r.Header.Get("Origin")
  return strings.HasPrefix(origin,"https://")&&strings.HasSuffix(origin,".ts.net:8443")
 }}
 c,err:=up.Upgrade(w,r,nil);if err!=nil{return}
 p:=&peer{Conn:c};defer p.Close()
 c.SetReadLimit(512);c.SetReadDeadline(time.Now().Add(6*time.Second))
 t,b,err:=c.ReadMessage();if err!=nil||t!=1||!accept(p,admin,string(b)){p.message("denied");return}
 defer leave(p)
 if admin{c.SetReadLimit(12<<20)}
 c.SetReadDeadline(time.Time{})
 if !admin{
  c.SetReadDeadline(time.Now().Add(60*time.Second))
  c.SetPongHandler(func(string)error{return c.SetReadDeadline(time.Now().Add(60*time.Second))})
  go func(){for{time.Sleep(22*time.Second);if c.WriteControl(websocket.PingMessage,nil,time.Now().Add(4*time.Second))!=nil{return}}}()
 }
 for{
  t,b,err=c.ReadMessage();if err!=nil{return}
  mu.Lock()
  if admin&&p==host{
   v:=viewer
   if t==1&&string(b)=="refresh"&&v==nil{invite();mu.Unlock();continue}
   if v==nil{mu.Unlock();continue}
   if t==1&&string(b)=="stop"{v.Close();allow=false;release();mu.Unlock();continue}
   if t==1&&strings.HasPrefix(string(b),"play "){allow=strings.HasPrefix(string(b),"play yes ")}
   mu.Unlock()
   if v.send(t,b)!=nil{v.Close()}
  }else{
   if p==viewer&&allow&&t==1{var e event;if json.Unmarshal(b,&e)==nil{input(e)}}
   mu.Unlock()
  }
 }
}}
func listen()net.Listener{l,e:=net.Listen("tcp4","127.0.0.1:0");if e!=nil{panic(e)};return l}
func main(){
 initDesktop()
 a,b:=listen(),listen()
 local:=a.Addr().String()
 fmt.Println("Mini HTTPS. Hold dette vinduet åpent. Stopp Funnel med Ctrl+C etter bruk.")
 fmt.Println("tailscale funnel --https=8443 http://"+b.Addr().String())
 go startBrowser("http://"+local+"/#"+localKey+"!"+b.Addr().String())
 run:=func(l net.Listener,isHost bool){s:=http.Server{Handler:serve(isHost,local),ReadHeaderTimeout:5*time.Second,IdleTimeout:15*time.Second};panic(s.Serve(l))}
 go run(b,false);run(a,true)
}
