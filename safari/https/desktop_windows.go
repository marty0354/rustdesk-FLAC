package main
import("fmt";"os";"os/exec";"path/filepath";"syscall")
var user=syscall.NewLazyDLL("user32.dll")
var mouse=user.NewProc("mouse_event")
var key=user.NewProc("keybd_event")
var keys=map[string]int{"Space":32,"Escape":27,"Enter":13,"Tab":9,"Backspace":8,"Delete":46,"ArrowDown":40,"ArrowLeft":37,"ArrowRight":39,"ArrowUp":38,"ShiftLeft":16,"ShiftRight":16,"ControlLeft":17,"ControlRight":17,"AltLeft":18,"AltRight":18,"Home":36,"End":35,"PageUp":33,"PageDown":34,"Minus":189,"Equal":187,"Period":190,"Comma":188}
var held=map[int]bool{}
var buttons [3]bool
var width,height uintptr
func initDesktop(){
 user.NewProc("SetProcessDPIAware").Call()
 metric:=user.NewProc("GetSystemMetrics")
 width,_,_=metric.Call(0);height,_,_=metric.Call(1)
 for i:=0;i<26;i++{keys[fmt.Sprintf("Key%c",'A'+i)]=65+i}
 for i:=0;i<10;i++{keys[fmt.Sprintf("Digit%d",i)]=48+i}
}
func startBrowser(url string){
 for _,v:=range []string{"ProgramFiles(x86)","ProgramFiles"}{
  root:=os.Getenv(v);if root==""{continue}
  path:=filepath.Join(root,"Microsoft","Edge","Application","msedge.exe")
  if exec.Command(path,"--new-window",url).Start()==nil{return}
 }
 if exec.Command("rundll32.exe","url.dll,FileProtocolHandler",url).Start()!=nil{fmt.Println("Start Edge lokalt:",url)}
}
func release(){
 for k:=range held{key.Call(uintptr(k),0,2,0);delete(held,k)}
 for i,b:=range buttons{if b{mouse.Call(uintptr(4<<(2*i)),0,0,0,0);buttons[i]=false}}
}
func input(e event){
 switch e.Kind{
 case "release":release()
 case "keydown","keyup":
  k:=keys[e.Code];if k==0{return}
  if e.Kind=="keyup"{if held[k]{key.Call(uintptr(k),0,2,0);delete(held,k)}}else{held[k]=true;key.Call(uintptr(k),0,0,0)}
 case "move","down","up","wheel":
  if e.X<0||e.X>1||e.Y<0||e.Y>1{return}
  user.NewProc("SetCursorPos").Call(uintptr(e.X*float64(width-1)),uintptr(e.Y*float64(height-1)))
  if e.Kind=="wheel"{d:=-120;if e.Delta<0{d=120};mouse.Call(2048,0,0,uintptr(d),0);return}
  if e.Button<0||e.Button>2||e.Kind=="move"{return}
  i:=[3]int{0,2,1}[e.Button];flag:=uintptr(2<<(2*i))
  if e.Kind=="up"{if !buttons[i]{return};flag*=2}
  buttons[i]=e.Kind=="down";mouse.Call(flag,0,0,0,0)
 }
}
