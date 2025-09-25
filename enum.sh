#!/bin/bash

set -euo pipefail
OUT="$HOME/Desktop/mac_triage_$(date +%Y%m%d_%H%M%S).txt"

log(){ echo -e "\n### $1 ###" | tee -a "$OUT"; }
say(){ echo "$1" | tee -a "$OUT"; }

log "System Info"
sw_vers | tee -a "$OUT"
id | tee -a "$OUT"

log "Users (non-system)"
dscl . list /Users | grep -v '^_' | tee -a "$OUT"

log "Login Items (classic)"
osascript -e 'tell application "System Events" to get the name of every login item' 2>/dev/null | tee -a "$OUT" || true

log "LaunchAgents/Daemons (user & system)"
for d in "$HOME/Library/LaunchAgents" /Library/LaunchAgents /Library/LaunchDaemons; do
  [ -d "$d" ] || continue
  say "-- $d"
  ls -al "$d" | tee -a "$OUT"
  # Grep for common RAT-y patterns in plists
  grep -H -iE '(curl|wget|bash -c|python|perl|ruby|php|osascript|launchctl|nc |socat|reverse|base64|eval|http[s]?://)' "$d"/*.plist 2>/dev/null | tee -a "$OUT" || true
done

log "launchctl user services (top lines)"
launchctl print "gui/$(id -u)" 2>/dev/null | head -n 150 | tee -a "$OUT" || true

log "Sharing services status"
sudo systemsetup -getremotelogin 2>/dev/null | tee -a "$OUT" || true
launchctl print system/com.apple.screensharing 2>/dev/null | head -n 40 | tee -a "$OUT" || true
launchctl print system/com.apple.RemoteManagement 2>/dev/null | head -n 40 | tee -a "$OUT" || true

log "Proxies (scutil + per-service)"
scutil --proxy | tee -a "$OUT"
while IFS= read -r svc; do
  [ -z "$svc" ] && continue
  say "-- $svc"
  networksetup -getwebproxy "$svc" 2>/dev/null | tee -a "$OUT" || true
  networksetup -getsecurewebproxy "$svc" 2>/dev/null | tee -a "$OUT" || true
  networksetup -getautoproxyurl "$svc" 2>/dev/null | tee -a "$OUT" || true
done < <(networksetup -listallnetworkservices | tail -n +2)

log "Cron & periodic"
crontab -l 2>/dev/null | tee -a "$OUT" || true
sudo cat /etc/crontab 2>/dev/null | tee -a "$OUT" || true
for p in daily weekly monthly; do
  say "-- /etc/periodic/$p (ls)"
  ls -al "/etc/periodic/$p" 2>/dev/null | tee -a "$OUT" || true
done

log "Profiles (device/config mgmt)"
profiles status -type enrollment 2>/dev/null | tee -a "$OUT" || true
sudo profiles show -type configuration 2>/dev/null | tee -a "$OUT" || true

log "Browsers: Chrome/Edge extension dirs"
for b in "Google/Chrome" "Microsoft Edge"; do
  dir="$HOME/Library/Application Support/$b/Default/Extensions"
  [ -d "$dir" ] && { say "-- $dir"; ls -al "$dir" | tee -a "$OUT"; }
done

log "Hosts file & SSH authorized_keys"
sudo sed -n '1,120p' /etc/hosts 2>/dev/null | tee -a "$OUT" || true
for uhome in /Users/*; do
  [ -d "$uhome/.ssh" ] && { say "-- $uhome/.ssh/authorized_keys"; sudo sed -n '1,80p' "$uhome/.ssh/authorized_keys" 2>/dev/null | tee -a "$OUT" || true; }
done

log "Done. Review $OUT"
echo "Saved to $OUT"
