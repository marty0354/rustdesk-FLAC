package main
import(
 "net"
 "fmt"
 "github.com/pion/turn/v4"
)
var relayKey=token()
var relayURL string
func tail(ip net.IP)bool{v:=ip.To4();return v!=nil && v[0]==100 && v[1]>=64 && v[1]<=127}
func tailIP()net.IP{
 list,_:=net.Interfaces()
 for _,i:=range list{
  if i.Name!="Tailscale" || i.Flags&net.FlagUp==0{continue}
  addrs,_:=i.Addrs()
  for _,a:=range addrs{if n,ok:=a.(*net.IPNet);ok&&tail(n.IP){return n.IP.To4()}}
 }
 return nil
}
func startRelay(ip net.IP, port int)*turn.Server{
 endpoint:=fmt.Sprintf("%s:%d",ip,port)
 conn,err:=net.ListenPacket("udp4",endpoint);if err!=nil{panic(err)}
 relayURL="turn:"+endpoint+"?transport=udp"
 server,err:=turn.NewServer(turn.ServerConfig{
 Realm:"mini",AuthHandler:func(user,realm string,src net.Addr)([]byte,bool){
  if user!="mini"||realm!="mini"{return nil,false}
  return turn.GenerateAuthKey(user,realm,relayKey),true
 },
 PacketConnConfigs:[]turn.PacketConnConfig{{
 PacketConn:conn,
 PermissionHandler:func(client net.Addr,peer net.IP)bool{return peer.Equal(ip)},
 RelayAddressGenerator:&turn.RelayAddressGeneratorStatic{RelayAddress:ip,Address:ip.String()},
 }},
 })
 if err!=nil{panic(err)}
 return server
}
