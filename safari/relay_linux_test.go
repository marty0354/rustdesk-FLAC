package main
import("encoding/json";"net";"os";"time";"testing")
func TestLocalRelay(t *testing.T){
 if os.Getenv("MINI_RELAY_TEST")!="yes"{t.Skip()}
 addrs,_:=net.InterfaceAddrs()
 for _,a:=range addrs{
  if n,ok:=a.(*net.IPNet);ok&&n.IP.To4()!=nil&&!n.IP.IsLoopback(){
   server:=startRelay(n.IP.To4(),34578);defer server.Close()
   b,_:=json.Marshal(map[string]string{"urls":relayURL,"username":"mini","credential":relayKey})
   if e:=os.WriteFile("/tmp/mini-ice.json",b,0600);e!=nil{t.Fatal(e)}
   time.Sleep(85*time.Second);return
  }
 }
 t.Fatal("Missing test IP")
}
