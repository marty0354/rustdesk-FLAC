// Mini LAN. One attended screen share, no external signalling service.
package main
import (
 "crypto/rand"
 _ "embed"
 "encoding/hex"
 "encoding/json"
 "fmt"
 "io"
 "net"
 "net/http"
 "strings"
 "sync"
 "time"
)
//go:embed index.html
var page string
type event struct{Kind,Code string; X,Y float64; Button,Delta int}
var mu sync.Mutex
var offer,answer []byte
var owner string
var allow bool
var session int
func token()string{var b [16]byte;if _,err:=rand.Read(b[:]);err!=nil{panic(err)};return hex.EncodeToString(b[:])}
var secret=token()
var valid=map[string]bool{}
var local string
func serve(w http.ResponseWriter,r *http.Request){
 w.Header().Set("Cache-Control","no-store")
 w.Header().Set("X-Frame-Options","DENY")
 w.Header().Set("Referrer-Policy","no-referrer")
 w.Header().Set("Content-Security-Policy","default-src 'self'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; frame-ancestors 'none'; object-src 'none'; base-uri 'none'")
 ip,_,_:=net.SplitHostPort(r.RemoteAddr)
 addr:=net.ParseIP(ip)
 host:=addr.IsLoopback() && r.Host==local
 if !host && (!addr.IsPrivate() || !valid[r.Host]){http.Error(w,"LAN",403);return}
 if r.Method=="GET" && r.URL.Path=="/"{w.Header().Set("Content-Type","text/html; charset=utf-8");io.WriteString(w,page);return}
 if r.Method!="POST" || r.Header.Get("Origin")!="http://"+r.Host || r.Header.Get("X-Mini")!="1"{http.Error(w,"Origin",403);return}
 admin:=host && r.Header.Get("X-Local")==secret
 data,err:=io.ReadAll(http.MaxBytesReader(w,r.Body,65536));if err!=nil{http.Error(w,"Size",413);return}
 mu.Lock();defer mu.Unlock()
 id:=r.Header.Get("X-Session")
 switch {
 case admin && r.URL.Path=="/pending":
  if len(offer)>0{json.NewEncoder(w).Encode(map[string]any{"sdp":string(offer),"id":session,"ip":owner})}
 case admin && r.URL.Path=="/reset":
  release();allow=false;offer=nil;answer=nil;owner="";session++
 case admin && r.URL.Path=="/answer" && id==fmt.Sprint(session) && len(offer)>0:
  answer=data;allow=r.Header.Get("X-Input")=="yes"
 case admin && r.URL.Path=="/input" && allow && id==fmt.Sprint(session):
  var e event;if len(data)<300 && json.Unmarshal(data,&e)==nil{input(e)}
 case !host && r.URL.Path=="/offer" && len(offer)==0 && len(data)>0:
  session++;owner=ip;offer=data;fmt.Fprint(w,session)
 case !host && r.URL.Path=="/result" && owner==ip && id==fmt.Sprint(session):
  w.Write(answer)
 default: http.Error(w,"Busy or closed",409)
 }
}
func main(){
 defer func(){if e:=recover();e!=nil{fmt.Println(e);fmt.Scanln()}}()
 initDesktop()
 l,err:=net.Listen("tcp4",":0");if err!=nil{panic(err)}
 port:=l.Addr().(*net.TCPAddr).Port
 local=fmt.Sprintf("127.0.0.1:%d",port)
 var urls []string
 addrs,_:=net.InterfaceAddrs()
 for _,a:=range addrs{
  if n,ok:=a.(*net.IPNet);ok && n.IP.To4()!=nil && n.IP.IsPrivate(){
   name:=fmt.Sprintf("%s:%d",n.IP,port);valid[name]=true;urls=append(urls,"http://"+name)
  }
 }
 if len(urls)==0{panic("Fant ikke et privat IPv4-nett.")}
 fmt.Println("Mini LAN - Stopp skjermdeling i Edge og lukk dette vinduet for å avslutte. Bruk kun på eget privat nett.")
 fmt.Println("Safari:", strings.Join(urls,"  "))
 url:="http://"+local+"/#"+secret+"!"+strings.Join(urls,",")
 go startBrowser(url)
 server:=http.Server{Handler:http.HandlerFunc(serve),ReadHeaderTimeout:4*time.Second,ReadTimeout:8*time.Second,WriteTimeout:10*time.Second,IdleTimeout:30*time.Second,MaxHeaderBytes:8192}
 panic(server.Serve(l))
}
