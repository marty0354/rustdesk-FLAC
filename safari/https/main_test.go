package main
import("testing";"time")
func TestDenied(t *testing.T){
 p:=&peer{}
 if accept(p,true,"wrong")||accept(p,false,""){t.Fatal()}
 host=&peer{};pass=token(10);expiry=time.Now().Add(time.Minute)
 if accept(p,false,"wrong")||allow{t.Fatal()}
 expiry=time.Now().Add(-time.Minute)
 if accept(p,false,pass){t.Fatal()}
 host=nil
}
