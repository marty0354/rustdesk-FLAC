package main
import("net/http/httptest";"testing";"strings";"net/http")
func TestAccess(t *testing.T){
 local="127.0.0.1:8080";valid["100.101.1.1:8080"]=true
 for _,v:=range []struct{route string;admin bool;code int}{{"/input",false,409},{"/pending",false,409},{"/offer",false,200},{"/offer",false,409},{"/pending",true,200},{"/answer",false,409},{"/reset",true,200}}{
 h:="100.101.1.1:8080";ip:="100.101.1.2:9000";if v.admin{h=local;ip="127.0.0.1:9001"}
 r:=httptest.NewRequest(http.MethodPost,"http://"+h+v.route,strings.NewReader("sdp"));r.RemoteAddr=ip;r.Header.Set("Origin","http://"+h);r.Header.Set("X-Mini","1");if v.admin{r.Header.Set("X-Local",secret)}
 w:=httptest.NewRecorder();serve(w,r);if w.Code!=v.code{t.Fatal(v.route,w.Code)}
 }
}
