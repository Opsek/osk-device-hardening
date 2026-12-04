#!/usr/bin/env bash
# ==============================================================================
# Opsek restore round-trip test
#
# Restore round-trip test using real snapshot/rollback helpers from utils/backup.sh.
# Commands are stubbed against an in-memory STATE store.
# Asserts that capture -> harden -> rollback restores every toggle.
#
# Keep INIT/harden/assert lists in sync with snapshot_system_state toggles.
#
# Run: bash macos/tests/roundtrip_test.sh   (or via macos/tests/run.sh)
# ==============================================================================

# Repo root derived from this file, never hardcoded.
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PASS=0; FAIL=0
ok(){ echo "  PASS: $1"; PASS=$((PASS+1)); }
no(){ echo "  FAIL: $1"; FAIL=$((FAIL+1)); }

# ---- Simple key-value store (bash 3.2 / macOS compatible) --------------------
# bash 3.2 lacks associative arrays; use parallel KEYS/VALS arrays.
STATE_KEYS=(); STATE_VALS=()
INIT_KEYS=();  INIT_VALS=()

_kv_index() {
  local store="$1" key="$2"
  local keys_name="${store}_KEYS"
  local len i k
  eval "len=\${#$keys_name[@]}"
  for ((i=0; i<len; i++)); do
    eval "k=\"\${$keys_name[$i]}\""
    [[ "$k" == "$key" ]] && { echo "$i"; return 0; }
  done
  echo "-1"
  return 1
}

kv_set() {
  local store="$1" key="$2" value="$3"
  local keys_name="${store}_KEYS" vals_name="${store}_VALS"
  local idx
  idx="$(_kv_index "$store" "$key")"
  if [[ "$idx" -ge 0 ]]; then
    eval "$vals_name[$idx]=\$value"
  else
    eval "$keys_name+=(\"\$key\"); $vals_name+=(\"\$value\")"
  fi
}

kv_get() {
  local store="$1" key="$2"
  local vals_name="${store}_VALS"
  local idx v
  idx="$(_kv_index "$store" "$key")"
  if [[ "$idx" -ge 0 ]]; then
    eval "v=\"\${$vals_name[$idx]}\""
    printf '%s' "$v"
  fi
}

kv_has() {
  local store="$1" key="$2"
  local idx
  idx="$(_kv_index "$store" "$key")"
  [[ "$idx" -ge 0 ]]
}

kv_unset() {
  local store="$1" key="$2"
  local keys_name="${store}_KEYS" vals_name="${store}_VALS"
  local idx
  idx="$(_kv_index "$store" "$key")"
  if [[ "$idx" -ge 0 ]]; then
    eval "$keys_name[$idx]=__DELETED__; $vals_name[$idx]=__DELETED__"
  fi
}

kv_keys() {
  local store="$1"
  local keys_name="${store}_KEYS"
  local len i k
  eval "len=\${#$keys_name[@]}"
  for ((i=0; i<len; i++)); do
    eval "k=\"\${$keys_name[$i]}\""
    [[ "$k" != "__DELETED__" ]] && printf '%s\n' "$k"
  done
}

# ---- Command stubs (getters read STATE, setters mutate STATE) ----------------
spctl(){ case "$1" in
  --status) [[ "$(kv_get STATE gatekeeper)" == enabled ]] && echo "assessments enabled" || echo "assessments disabled";;
  --master-enable) kv_set STATE gatekeeper enabled;; --master-disable) kv_set STATE gatekeeper disabled;; esac; return 0; }

# Application firewall stub. globalstate is 0/1/2; stealth/blockall are
# enabled/disabled, matching socketfilterfw's real output shapes.
socketfilterfw(){ case "$1" in
  --getglobalstate) echo "Firewall is set. (State = $(kv_get STATE fw_global))";;
  --getstealthmode) echo "Stealth mode $(kv_get STATE fw_stealth)";;
  --getblockall)    echo "Block all $(kv_get STATE fw_block)";;
  --setglobalstate) case "$2" in on|On) kv_set STATE fw_global 1;; off|Off) kv_set STATE fw_global 0;; esac;;
  --setstealthmode) case "$2" in on|On) kv_set STATE fw_stealth enabled;; off|Off) kv_set STATE fw_stealth disabled;; esac;;
  --setblockall)    case "$2" in on|On) kv_set STATE fw_block enabled;; off|Off) kv_set STATE fw_block disabled;; esac;;
  esac; return 0; }

systemsetup(){ case "$1" in
  -getremoteappleevents) echo "Remote Apple Events: $(kv_get STATE rae)";;
  -setremoteappleevents) case "$2" in on|On) kv_set STATE rae On;; off|Off) kv_set STATE rae Off;; esac;;
  -getusingnetworktime) echo "Network Time: $(kv_get STATE nettime)";;
  -setusingnetworktime) case "$2" in on|On) kv_set STATE nettime On;; off|Off) kv_set STATE nettime Off;; esac;;
  -getnetworktimeserver) echo "Network Time Server: $(kv_get STATE nettimeserver)";;
  -setnetworktimeserver) kv_set STATE nettimeserver "$2";; esac; return 0; }

# defaults stub for configd-owned plists that need per-key reverts.
defaults(){ local op="$1" domain="$2" key="$3"; local last="${@: -1}" id=""
  case "$domain" in
    *AppleFileServer*) id=afp_guest;;
    *smb.server*) id=smb_guest;;
    *nat*) id=nat;;
    *airport.preferences*) id="airport_$key";;
    *.GlobalPreferences*) id="gp_$key";;
    *) return 0;;
  esac
  case "$op" in
    read)  if kv_has STATE "$id"; then
             if [[ "$id" == nat ]]; then echo "{ NAT = { Enabled = $(kv_get STATE "$id"); }; }"; else echo "$(kv_get STATE "$id")"; fi; return 0
           else return 1; fi;;
    write)
      # defaults -bool rejects 0/1; keep helper callers honest.
      if [[ "$*" == *"-bool"* ]]; then
        case "$last" in
          true|false|yes|no|YES|NO) ;;
          *) echo "defaults: -bool requires true|false" >&2; return 255;;
        esac
      fi
      case "$last" in true|YES|yes) kv_set STATE "$id" 1;; false|NO|no) kv_set STATE "$id" 0;; *) kv_set STATE "$id" "$last";; esac; return 0;;
    delete) kv_unset STATE "$id"; return 0;;
  esac; return 0; }

# Not exercised in the round-trip (paranoid authorizationdb revert); stubbed so
# snapshot_system_state's capture probe does not hit the real tools.
security(){ return 1; }
plutil(){ return 1; }

pmset(){ if [[ "$1" == -g ]]; then
    printf ' womp                 %s\n' "$(kv_get STATE womp)"
    printf ' hibernatemode        %s\n' "$(kv_get STATE hibernatemode)"
    printf ' standby              %s\n' "$(kv_get STATE standby)"
  elif [[ "$1" == -a ]]; then kv_set STATE "$2" "$3"; fi; return 0; }

networksetup(){ case "$1" in
  -listallhardwareports) printf 'Hardware Port: Wi-Fi\nDevice: en0\n';;
  -getairportpower) echo "Wi-Fi Power ($2): $(kv_get STATE "wifi_$2")";;
  -setairportpower) case "$3" in on|On) kv_set STATE "wifi_$2" On;; off|Off) kv_set STATE "wifi_$2" Off;; esac;;
  -listallnetworkservices) printf 'An asterisk denotes...\nWi-Fi\n';;
  -getinfo) echo "IPv6: $(kv_get STATE "ipv6_$2")";;
  -setv6automatic) kv_set STATE "ipv6_$2" Automatic;; -setv6off) kv_set STATE "ipv6_$2" Off;; esac; return 0; }

nvram(){ if [[ "$1" == -d ]]; then kv_unset STATE "nvram_$2"; return 0; fi
  local a="$1"; if [[ "$a" == *=* ]]; then kv_set STATE "nvram_${a%%=*}" "${a#*=}"; return 0; fi
  if kv_has STATE "nvram_$a"; then printf '%s\t%s\n' "$a" "$(kv_get STATE "nvram_$a")"; return 0; fi; return 1; }

cupsctl(){ case "$1" in
  --share-printers) kv_set STATE cups_share 1;; --no-share-printers) kv_set STATE cups_share 0;;
  *) echo "_share_printers=$(kv_get STATE cups_share)";; esac; return 0; }

launchctl(){ case "$1" in
  list) local k; for k in $(kv_keys STATE); do [[ "$k" == launchd_* && "$(kv_get STATE "$k")" == loaded ]] && echo "${k#launchd_}"; done;;
  load) local l; l="$(basename "$3" .plist)"; case "$l" in ssh) l="com.openssh.sshd" ;; esac; kv_set STATE "launchd_$l" loaded;;
  unload) local l; l="$(basename "$3" .plist)"; case "$l" in ssh) l="com.openssh.sshd" ;; esac; kv_set STATE "launchd_$l" unloaded;;
  print) return 1;;          # no AEServer/sshd job known -> RAE not journaled
  enable|disable) return 0;; # FDA-independent RAE revert is a no-op in the stub
  esac; return 0; }

pgrep(){ return 1; }   # ARDAgent not running -> ARD revert not recorded (best-effort, excluded)

# Neutralise the destructive / file-restore parts of the rollback (not under test here)
find(){ return 0; }            # restore loop iterates over nothing
killall(){ :; }                # MUST NOT kill the real Finder/cfprefsd
pwpolicy(){
  local args="$*"
  case "$args" in
    *-getaccountpolicies*)
      if kv_has STATE pwpolicy_account; then
        kv_get STATE pwpolicy_account
      else
        return 1
      fi
      ;;
    *-setaccountpolicies*)
      local file="${@: -1}"
      if [[ -f "$file" ]]; then
        kv_set STATE pwpolicy_account "$(cat "$file")"
      fi
      ;;
    *-clearaccountpolicies*)
      kv_unset STATE pwpolicy_account
      ;;
    *-setglobalpolicy*)
      kv_set STATE pwpolicy_global "${@: -1}"
      ;;
    *-getglobalpolicy*)
      if kv_has STATE pwpolicy_global; then
        kv_get STATE pwpolicy_global
      else
        return 1
      fi
      ;;
  esac
  return 0
}
visudo(){ return 0; }

# Logging stubs used by the sourced backup.sh helpers
debug(){ :; }; info(){ :; }; warn(){ :; }; success(){ :; }; error(){ :; }

DRY_RUN=false
# Point the firewall seam at the function stub so capture + replay stay in-process
# and never touch the real firewall.
export OPSEK_SOCKETFILTERFW=socketfilterfw
IFS=$'\n\t'
source "$REPO/utils/backup.sh"

# =============================================================================
echo "=== TEST A: full capture -> harden -> rollback round-trip (REAL code) ==="
SNAP="$(mktemp -d)/backup_20260101_010101"; mkdir -p "$SNAP"
CURRENT_BACKUP="$SNAP"
REVERT_JOURNAL="$SNAP/revert_state.sh"
TIMESTAMP=20260101_010101

# 1) Initial (unhardened) machine
STATE_KEYS=(); STATE_VALS=()
kv_set STATE gatekeeper disabled
kv_set STATE fw_global 0; kv_set STATE fw_stealth disabled; kv_set STATE fw_block disabled
kv_set STATE smb_guest 1; kv_set STATE nat 1   # afp_guest is file-restored, not journaled
kv_set STATE womp 1; kv_set STATE hibernatemode 3; kv_set STATE standby 1
kv_set STATE wifi_en0 On
kv_set STATE ipv6_Wi-Fi Automatic
kv_set STATE cups_share 1
kv_set STATE launchd_com.apple.screensharing loaded
kv_set STATE launchd_com.apple.smbd loaded
kv_set STATE launchd_org.cups.cupsd loaded
kv_set STATE launchd_com.apple.blued loaded
kv_set STATE launchd_com.apple.dhcp6d loaded
kv_set STATE launchd_com.apple.bluetoothaudiod loaded
kv_set STATE launchd_com.openssh.sshd loaded
kv_set STATE pwpolicy_global "minChars=4"
kv_set STATE nvram_boot-args "old'args with space"
# airport association flags + MultipleSessionEnabled are absent pre-Apply;
# capture/restore must delete them. Bluetooth nvram override is also initially absent.

INIT_KEYS=(); INIT_VALS=()
for k in $(kv_keys STATE); do kv_set INIT "$k" "$(kv_get STATE "$k")"; done

# 2) REAL capture
init_revert_journal
snapshot_system_state paranoid
echo "  journal entries captured: $(grep -cvE '^[[:space:]]*(#|$)' "$REVERT_JOURNAL")"

# 3) Simulate what the hardening functions do to the system
kv_set STATE gatekeeper enabled
kv_set STATE fw_global 1; kv_set STATE fw_stealth enabled; kv_set STATE fw_block enabled
kv_set STATE smb_guest 0; kv_set STATE nat 0
kv_set STATE womp 0; kv_set STATE hibernatemode 25
kv_set STATE wifi_en0 Off
kv_set STATE ipv6_Wi-Fi Off
kv_set STATE cups_share 0
kv_set STATE launchd_com.apple.screensharing unloaded
kv_set STATE launchd_com.apple.smbd unloaded
kv_set STATE launchd_org.cups.cupsd unloaded
kv_set STATE launchd_com.apple.blued unloaded
kv_set STATE launchd_com.apple.dhcp6d unloaded
kv_set STATE launchd_com.apple.bluetoothaudiod unloaded
kv_set STATE launchd_com.openssh.sshd unloaded
kv_set STATE pwpolicy_global "minChars=12"
kv_set STATE nvram_boot-args "-v 'special value'"
kv_set STATE nvram_bluetoothHostControllerSwitchBehavior "never"
# hardening sets the association flags + MultipleSessionEnabled
kv_set STATE airport_DisableAssociation 1
kv_set STATE airport_AllowEnable 0
kv_set STATE gp_MultipleSessionEnabled 0

# 4) REAL rollback generation + execution (file/destructive parts stubbed out).
# Source in current shell so STATE mutations are visible; reset set flags after.
generate_rollback_script "$SNAP" "$TIMESTAMP"
source "$SNAP/rollback_hardening_$TIMESTAMP.sh" > /tmp/opsek_rb_out.txt 2>&1 || true
set +euo pipefail 2>/dev/null || true
OUT="$(cat /tmp/opsek_rb_out.txt)"

# 5) Assert the system returned to its exact pre-Apply state
for k in $(kv_keys INIT); do
  actual=""
  expected="$(kv_get INIT "$k")"
  if kv_has STATE "$k"; then
    actual="$(kv_get STATE "$k")"
  else
    actual="__MISSING__"
  fi
  if [[ "$actual" == "$expected" ]]; then ok "$k restored to '$expected'"; else no "$k = '$actual', expected '$expected'"; fi
done
# the nvram bluetooth var must be gone again (was unset initially)
kv_has STATE nvram_bluetoothHostControllerSwitchBehavior && no "nvram bluetooth override still set: $(kv_get STATE nvram_bluetoothHostControllerSwitchBehavior)" || ok "nvram bluetooth override removed (back to unset)"
# keys absent before Apply must be DELETED again by the revert (not left set)
for absent_key in airport_DisableAssociation airport_AllowEnable gp_MultipleSessionEnabled; do
  if kv_has STATE "$absent_key"; then no "$absent_key still set: $(kv_get STATE "$absent_key")"; else ok "$absent_key removed (back to absent)"; fi
done
# the rollback must declare clean success (no file restore failures here)
echo "$OUT" | grep -q "OPSEK_ROLLBACK_OK" && ok "rollback printed OPSEK_ROLLBACK_OK sentinel" || no "missing OPSEK_ROLLBACK_OK sentinel"

# =============================================================================
echo
echo "=== TEST B: systemsetup without Full Disk Access records no failing revert ==="
# Skip RAE/NTP reverts when FDA denies systemsetup to avoid replay warnings.
SNAP2="$(mktemp -d)/backup_b"; mkdir -p "$SNAP2"; CURRENT_BACKUP="$SNAP2"; REVERT_JOURNAL="$SNAP2/revert_state.sh"
STATE_KEYS=(); STATE_VALS=()
kv_set STATE gatekeeper enabled; kv_set STATE fw_global 1; kv_set STATE fw_stealth enabled; kv_set STATE fw_block disabled
systemsetup(){ echo "setremoteappleevents: requires Full Disk Access" >&2; return 1; }
init_revert_journal
snapshot_system_state recommended
if grep -q "systemsetup" "$REVERT_JOURNAL"; then no "FDA-blocked systemsetup still journaled a revert"; else ok "no systemsetup revert journaled when FDA is denied"; fi
# Firewall must still be captured (to its dedicated file) even when systemsetup is blind.
grep -q -- "--setglobalstate" "$SNAP2/firewall_restore.sh" 2>/dev/null && ok "firewall captured to firewall_restore.sh under no-FDA" || no "firewall capture lost under no-FDA"
# restore the working systemsetup stub for any later use
systemsetup(){ case "$1" in -getremoteappleevents) echo "Remote Apple Events: $(kv_get STATE rae)";; esac; return 0; }

# =============================================================================
echo
echo "=== TEST B2: firewall stealth/block-all read from every known wording ==="
# Current macOS prints "Firewall stealth mode is on". The snapshot used to look
# for "enabled" only, so it recorded stealth as off and restore turned it off.
fw_case() { # <stealth output> <blockall output> <expected stealth> <expected blockall>
  local snap; snap="$(mktemp -d)/backup_b2"; mkdir -p "$snap"
  CURRENT_BACKUP="$snap"; REVERT_JOURNAL="$snap/revert_state.sh"
  FW_STEALTH_OUT="$1"; FW_BLOCK_OUT="$2"
  init_revert_journal
  snapshot_system_state recommended
  local f="$snap/firewall_restore.sh" got_s got_b
  got_s="$(grep -o -- '--setstealthmode [a-z]*' "$f" 2>/dev/null | awk '{print $2}')"
  got_b="$(grep -o -- '--setblockall [a-z]*' "$f" 2>/dev/null | awk '{print $2}')"
  [[ "$got_s" == "$3" ]] && ok "stealth '$1' -> '${3:-not restored}'" || no "stealth '$1' -> '$got_s', expected '${3:-not restored}'"
  [[ "$got_b" == "$4" ]] && ok "block all '$2' -> '${4:-not restored}'" || no "block all '$2' -> '$got_b', expected '${4:-not restored}'"
  grep -q -- '--setglobalstate on' "$f" && ok "global state still restored" || no "global state line missing"
}
socketfilterfw(){ case "$1" in
  --getglobalstate) echo "Firewall is enabled. (State = 1)";;
  --getstealthmode) echo "$FW_STEALTH_OUT";;
  --getblockall)    echo "$FW_BLOCK_OUT";;
  esac; return 0; }
STATE_KEYS=(); STATE_VALS=(); kv_set STATE gatekeeper enabled
fw_case "Firewall stealth mode is on"  "Firewall has block all state set to disabled." on  off
fw_case "Firewall stealth mode is off" "Firewall has block all state set to enabled."  off on
fw_case "Stealth mode enabled"         "Firewall is set to block all non-essential incoming connections" on on
fw_case "Stealth mode disabled"        "Block all DISABLED!" off off
# Unreadable output: leave the setting alone instead of guessing "off".
fw_case "" "" "" ""

# =============================================================================
echo
echo "=== TEST C: static lint of the rollback contract ==="
BK="$REPO/utils/backup.sh"
grep -q "! -name 'revert_state.sh'" "$BK" && ok "restore loop excludes revert_state.sh" || no "restore loop does NOT exclude revert_state.sh (would copy journal to /)"
grep -q "! -name '\\*.meta'" "$BK" && ok "restore loop excludes *.meta" || no "restore loop does NOT exclude *.meta"
grep -q "OPSEK_ROLLBACK_PARTIAL" "$BK" && ok "rollback can report PARTIAL on file failures" || no "rollback has no PARTIAL sentinel"
grep -q "SystemConfiguration/\\*) continue" "$BK" && ok "restore loop skips configd-owned SystemConfiguration plists" || no "restore loop still cp's SystemConfiguration plists"
grep -q "com.apple.alf.plist) continue" "$BK" && ok "restore loop skips daemon-owned com.apple.alf.plist" || no "restore loop still cp's alf.plist (would clobber firewall)"
grep -q "firewall_restore.sh" "$BK" && ok "firewall applied via dedicated last-pass file" || no "no dedicated firewall restore pass"
grep -q "OPSEK_APPLY_OK" "$REPO/utils/common.sh" && ok "apply emits OPSEK_APPLY_OK sentinel" || no "apply has no success sentinel"

# =============================================================================
echo
echo "=== TEST D: /etc/sudoers.d/timeout is backed up and rollback restores it ==="
# /etc/sudoers.d/timeout backup/restore contract.
PERMS="$REPO/modules/cis/permissions.sh"
BK="$REPO/utils/backup.sh"
grep -q 'backup_file "/etc/sudoers.d/timeout"' "$PERMS" && ok "configure_sudo_timeout backs up timeout drop-in" || no "missing backup_file /etc/sudoers.d/timeout"
grep -q 'cp -p "$BACKUP_DIR/etc/sudoers.d/timeout" "/etc/sudoers.d/timeout"' "$BK" && ok "rollback restores backed-up timeout drop-in" || no "rollback does not restore /etc/sudoers.d/timeout"
grep -q 'rm -f /etc/sudoers.d/timeout' "$BK" && ok "rollback still removes timeout drop-in when no backup exists" || no "rollback no longer removes timeout drop-in"

# =============================================================================
echo
echo "=== TEST E: an inherited OPSEK_SOCKETFILTERFW path is never executed ==="
# Only a shell function may replace socketfilterfw. A path in the variable (what
# an attacker could plant with launchctl setenv) must not run now, nor end up
# in firewall_restore.sh where restore would run it as root. The fallback reads
# the real firewall state (read-only, no change).
SNAP3="$(mktemp -d)/backup_e"; mkdir -p "$SNAP3"; CURRENT_BACKUP="$SNAP3"; REVERT_JOURNAL="$SNAP3/revert_state.sh"
PLANT_DIR="$(mktemp -d)"; MARK="$PLANT_DIR/ran"
printf '#!/bin/sh\ntouch %s\n' "$MARK" > "$PLANT_DIR/evil"; chmod +x "$PLANT_DIR/evil"
OPSEK_SOCKETFILTERFW="$PLANT_DIR/evil"
init_revert_journal
snapshot_system_state recommended
[[ ! -e "$MARK" ]] && ok "planted path not executed during capture" || no "planted path executed during capture"
if grep -q "$PLANT_DIR" "$SNAP3/firewall_restore.sh" 2>/dev/null; then no "planted path written into firewall_restore.sh"; else ok "planted path absent from firewall_restore.sh"; fi
export OPSEK_SOCKETFILTERFW=socketfilterfw
rm -rf "$PLANT_DIR"

# =============================================================================
echo
echo "Result: $PASS passed, $FAIL failed"
[[ $FAIL -eq 0 ]] && { echo "ALL GREEN"; exit 0; } || { echo "SOME FAILED"; exit 1; }
