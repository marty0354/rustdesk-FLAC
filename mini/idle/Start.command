#!/bin/zsh -f
emulate -R zsh
setopt NO_UNSET
export PATH=/usr/bin:/bin:/usr/sbin:/sbin LC_ALL=C
umask 077
zmodload zsh/datetime || exit 1
die(){ print -r -- "$1" >&2; exit 1; }
[[ $(uname -s) == Darwin ]] || die "Dette skriptet er for macOS."
(( EUID != 0 )) || die "Kjør som vanlig bruker. Bare Apples powermetrics trenger administratorrettigheter."

cd "${0:A:h}" || exit 1
[[ $(uname -m) == arm64 ]] || die 'Krever Apple Silicon.'
checkclosed(){
 for name in MiniIdle RustDeskMini; do
  if pgrep -u "$UID" -x "$name" >/dev/null; then die "Avslutt $name med Cmd+Q og kjør på nytt."; fi
 done
}
checkclosed
newapp="$PWD/out/Mini Idle.app"
if [[ ! -x "$newapp/Contents/MacOS/MiniIdle" ]]; then
 print 'Lager en egen Mini Idle-app. Eksisterende Mini forblir urørt.'
setopt NULL_GLOB
app=''
for a in "${0:A:h}/RustDesk Mini.app" "/Applications/RustDesk Mini.app" "$HOME/Applications/RustDesk Mini.app" "$HOME/Downloads/RustDesk Mini.app" "$HOME/Desktop/RustDesk Mini.app" "$HOME"/Downloads/RustDesk-Mini*/"RustDesk Mini.app"; do
  if [[ -x "$a/Contents/MacOS/RustDeskMini" ]]; then app=$a; break; fi
done
if [[ -z "$app" ]]; then
 app=$(osascript -e 'POSIX path of (choose file with prompt "Velg RustDesk Mini.app" of type {"com.apple.application-bundle"})') || exit 1
fi
[[ -x "$app/Contents/MacOS/RustDeskMini" ]] || die 'Fant ikke Mini.'

 /bin/bash ./build.sh "$app/Contents/Frameworks/librustdesk.dylib" || die 'Bygging eller oppstartstest feilet.'
fi
codesign --verify --deep --strict "$newapp" || die 'Signaturkontroll feilet.'
version=$(shasum -a 256 "$newapp/Contents/MacOS/MiniIdle" | cut -c1-12)
print 'Måler 12 sekunder uten vindu, deretter ca. 30 sekunder med Mini Idle.'
print 'Det svarte vinduet er tilsiktet. Vent med ⌘K til rapporten er klar.'
print 'For avbrudd og GPU trenger Apples powermetrics Mac-passordet ditt i Terminal.'
print 'Trykk Enter for full måling, eller skriv e og trykk Enter for enkel måling.'
read -r choice || exit 1

checkclosed
before=closed
work=$(mktemp -d "${TMPDIR:-/tmp}/minimeasure.XXXXXXXX") || exit 1
trap 'rm -rf -- "$work"' EXIT
out="$HOME/Desktop/Mini-Idle-$(date +%Y%m%d-%H%M%S).txt"
if ! touch "$out" 2>/dev/null; then out="$HOME/Downloads/${out:t}"; touch "$out" || die 'Kunne ikke skrive rapport.'; fi
pm=/usr/bin/powermetrics
typeset -a opts
opts=()
samplers=''
if [[ ${choice:l} != e && -x $pm ]] && sudo -v -p 'Mac-passord (vises ikke, Ctrl+C for å avbryte): '; then
  helptext=$("$pm" -h 2>&1)
  for opt in --show-process-gpu --show-process-netstats; do
    if [[ "$helptext" == *"$opt"* ]]; then opts+=("$opt"); fi
  done
  for s in tasks,interrupts,cpu_power,gpu_power tasks,cpu_power,gpu_power tasks,interrupts tasks; do
    if sudo -n "$pm" -i 150 -n 1 --samplers "$s" "${opts[@]}" >/dev/null 2>&1; then samplers=$s; break; fi
  done
  if [[ -z "$samplers" ]]; then
    opts=()
    for s in tasks,interrupts,cpu_power,gpu_power tasks,cpu_power,gpu_power tasks; do
      if sudo -n "$pm" -i 150 -n 1 --samplers "$s" >/dev/null 2>&1; then samplers=$s; break; fi
    done
  fi
fi
print "MacOS $(sw_vers -productVersion) $(uname -m) | Mini sha256 prefix $version | test v2" >"$out"
print "Before: ${before:-unknown} | samplers=${samplers:-none} ${opts[*]}" >>"$out"
print 'System-wide IRQ, power and residency. Intr and Pkg idle are per-task wakeups. Times relative to measurement start, approximate.' >>"$out"
cat > "$work/filter.awk" <<'AWK'
function emit() {
 if(!n)return
 printf "t=%.3f IRQ/s=%s IPI/s=%s timer/s=%s %s\n",t,(hasirq?sprintf("%.2f",irq):"NA"),(hasipi?sprintf("%.2f",ipi):"NA"),(hastimer?sprintf("%.2f",timer):"NA"),hw
 printf "%s",rows
}
function reset(){irq=ipi=timer=hasirq=hasipi=hastimer=0;hw=rows=""}
/Sampled system activity/ {
 emit(); reset();n++;dt=0.5
 if(match($0,/[0-9.]+ms elapsed/))dt=(substr($0,RSTART,RLENGTH)+0)/1000
 t+=dt;next
}
!n {next}
/^Name +ID +CPU/ {if(!header++){print "Tasks: " $0};next}
{p=tolower($1)}
(p=="miniidle" || p=="rustdeskmini" || p=="safari" || p ~ /^com[.]apple[.]webkit[.]/ || p=="parsecd" || p=="windowserver" || p=="coreaudiod" || p=="kernel_task" || p=="all_tasks" || p=="powermetrics" || p=="top" || p=="audiomxd" || p=="vtdecoderservice" || p=="vtencoderservice") && $2 ~ /^-?[0-9]+$/ {
 row=$1
 for(i=2;i<=NF;i++)if($i ~ /^[-+.0-9%]+$/)row=row " " $i
 rows=rows "  " row "\n";next
}
/Total IRQ:/ {irq+=$3;hasirq=1;next}
/IPI:/ {ipi+=$(NF-1);hasipi=1;next}
/TIMER:/ {timer+=$(NF-1);hastimer=1;next}
/^(GPU|[PE][0-9]*-Cluster|CPU [0-9]+) (HW active frequency|HW active residency|idle residency):/ {
 sub(/ *\(.*/,"");gsub(/-Cluster/,"");gsub(/ HW active frequency: */,"_MHz=");gsub(/ HW active residency: */,"_active=");gsub(/ idle residency: */,"_idle=");gsub(/ MHz/,"");hw=hw $0 " ";next
}
/^(CPU|GPU|ANE) Power: / {hw=hw $1 "_mW=" $3 " ";next}
END{emit(); if(!n)print "No powermetrics samples"}
AWK
cat > "$work/top.awk" <<'AWK'
$1=="PID"{n++;next}
n>1 && $1 ~ /^[0-9]+$/ && $3 ~ /^[0-9.]+$/ {
 p=tolower($2)
 if(p=="miniidle" || p=="rustdeskmini" || p=="safari" || p ~ /^com[.]apple[.]webkit[.]/ || p=="parsecd" || p=="windowserver" || p=="coreaudiod" || p=="kernel_task" || p=="top" || p=="powermetrics"){
  print n-1,$1,$2,$3,$4,$5,$6,$7
  k++
 }
}
END{if(!k)print "No top samples"}
AWK
stamp(){ printf 't=%.3f %s\n' "$(( EPOCHREALTIME - t0 ))" "$1" >>"$work/marks"; }
begin_measurement(){
  local duration=$1
  : >"$work/marks"
  t0=$EPOCHREALTIME
  pmjob=''
  if [[ -n "$samplers" ]]; then
    sudo -n "$pm" -n "$((2*duration))" -i 500 --samplers "$samplers" "${opts[@]}" 2>/dev/null | awk -f "$work/filter.awk" >"$work/power" &
    pmjob=$!
  fi
  top -l "$((duration+1))" -s 1 -stats pid,command,cpu,threads,idlew,csw,mem 2>/dev/null | awk -f "$work/top.awk" >"$work/top" &
  topjob=$!
}
finish_measurement(){
  wait "$topjob"
  if [[ -n "$pmjob" ]]; then wait "$pmjob"; fi
  stamp 'end'
  cat "$work/marks" >>"$out"
  print 'top: interval PID process CPU% threads IDLEW_counter context_switches_counter mem' >>"$out"
  cat "$work/top" >>"$out"
  if [[ -n "$pmjob" ]]; then cat "$work/power" >>"$out"; fi
}
if [[ -z "$samplers" ]]; then print 'Enkel måling uten powermetrics.'; else print "Utvidet måling: $samplers"; fi

observe(){
 osascript -l JavaScript - "$1" "$2" <<'JS' 2>/dev/null
ObjC.import("AppKit")
function run(args){
 var a=$.NSRunningApplication.runningApplicationWithProcessIdentifier(Number(args[0]))
 if(!a || !a.bundleIdentifier) return "absent"
 
 return "hidden="+a.hidden+" active="+a.active
}
JS
}

print '=== Idle ===' >>"$out"
begin_measurement 40
sleep 12
stamp 'OPEN'
open "$newapp" || stamp 'open failed'
sleep 6
pid=$(pgrep -u "$UID" -x MiniIdle | head -1)
if [[ "$pid" == <-> ]]; then
 info=$(observe "$pid" check)
 stamp "pid=$pid ${info:-unknown}"
 lsof -nP -a -p "$pid" -d txt -Fn 2>/dev/null | awk '/^n.*MiniIdle$/{ok=1} /librustdesk[.]dylib$/{lib=1} END{print "MiniIdle mapped=" (ok+0) " bridge mapped=" (lib+0)}' >>"$work/marks"
else
 stamp 'no MiniIdle process'
fi
finish_measurement
print 'Måling ferdig. Du kan nå bruke ⌘K i Mini Idle.'
print "Rapport: ${out:t}"
open -R "$out"
