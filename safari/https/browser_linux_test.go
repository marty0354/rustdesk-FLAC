package main
import("net";"net/http";"os";"testing";"time";"fmt")
func TestMedia(t *testing.T){
 if os.Getenv("MEDIA")!="1"{t.Skip()}
 a:=listen();addr:=a.Addr().String()
 b,err:=net.Listen("tcp4","127.0.0.1:8443");if err!=nil{t.Fatal(err)}
 go http.Serve(a,serve(true,addr))
 go http.ServeTLS(b,serve(false,addr),"/tmp/test.pem","/tmp/test.key")
 os.WriteFile("/tmp/url",[]byte(fmt.Sprintf("http://%s/#%s!test",addr,localKey)),0600)
 time.Sleep(100*time.Second)
}
