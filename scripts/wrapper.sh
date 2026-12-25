#!/usr/bin/env bash
# cc-statusline-widgets wrapper
# Invoked by CC as statusLine.command. Reads stdin JSON, renders 3 lines.
set -uo pipefail

CACHE_DIR="${CC_WIDGET_CACHE_DIR:-/tmp/cc-widget-cache}"
[[ -d "$CACHE_DIR" ]] || mkdir -p "$CACHE_DIR" 2>/dev/null

CYAN=$'\033[38;5;30m'
BLUE=$'\033[38;5;111m'
GREEN=$'\033[38;5;70m'
YELLOW=$'\033[38;5;178m'
RED=$'\033[38;5;160m'
RED_BOLD=$'\033[1;38;5;160m'
GRAY=$'\033[38;5;243m'
PURPLE=$'\033[38;5;141m'
RST=$'\033[0m'
BOLD=$'\033[1m'
NORM=$'\033[22m'

# ----- pill rendering layer (visual design adapted from Nanako0129/coralline,
#       which is itself a tribute to romkatv/powerlevel10k) -----
case "$0" in
  */*) _script_parent=${0%/*}; _script_parent=${_script_parent:-/} ;;
  *)   _script_parent=. ;;
esac
SCRIPT_DIR=$(cd -- "$_script_parent" && pwd)

WT_STYLE="pill"          # pill: powerline pills | lean: flat accent text
WT_THEME="claude-coral"  # any file in themes/<name>.conf
WT_LAYOUT="fixed"        # fixed: 3 semantic lines | auto: greedy wrap stream
WT_MAX_LINES=3           # auto only
WT_BAR_WIDTH=10
WT_BAR_FILL="▰"
WT_BAR_EMPTY="▱"

WT_CONF="${CC_WIDGETS_CONF:-$HOME/.claude/cc-widgets-theme.conf}"
[[ -f "$WT_CONF" ]] && . "$WT_CONF"

for _td in "$SCRIPT_DIR/themes" "$SCRIPT_DIR/../themes"; do
  if [[ -f "$_td/$WT_THEME.conf" ]]; then . "$_td/$WT_THEME.conf"; break; fi
done

VL_FG_TEXT=${VL_FG_TEXT:-231}
VL_FG_DIM=${VL_FG_DIM:-245}
VL_FG_OK=${VL_FG_OK:-114}
VL_FG_WARN=${VL_FG_WARN:-179}
VL_FG_HOT=${VL_FG_HOT:-167}

# map coralline theme palette onto this wrapper's widget set
WT_BG_MODEL=${WT_BG_MODEL:-${VL_BG_MODEL:-173}}
WT_BG_CACHE=${WT_BG_CACHE:-${VL_BG_5H:-237}}
WT_BG_SKILL=${WT_BG_SKILL:-${VL_BG_STYLE:-96}}
WT_BG_GIT_OK=${WT_BG_GIT_OK:-${VL_BG_GIT_OK:-65}}
WT_BG_GIT_DIRTY=${WT_BG_GIT_DIRTY:-${VL_BG_GIT_DIRTY:-130}}
WT_BG_COST=${WT_BG_COST:-${VL_BG_COST:-212,125,145}}
WT_BG_RUNAWAY=${WT_BG_RUNAWAY:-${VL_FG_HOT:-167}}
WT_BG_USAGE=${WT_BG_USAGE:-${VL_BG_7D:-236}}
WT_BG_USAGE2=${WT_BG_USAGE2:-${VL_BG_CTX:-238}}
WT_BG_VENDOR_LEGACY=${WT_BG_VENDOR:-}
WT_BG_VENDOR=${WT_BG_VENDOR:-${VL_BG_CLOCK:-70,80,110}}
WT_BG_CODEX=${WT_BG_CODEX:-${WT_BG_VENDOR_LEGACY:-${VL_BG_STYLE:-96}}}
WT_BG_GROK=${WT_BG_GROK:-${WT_BG_VENDOR_LEGACY:-${VL_BG_CLOCK:-70,80,110}}}
WT_BG_DEVIN=${WT_BG_DEVIN:-${VL_BG_DEVIN:-24,92,102}}
WT_BG_GLM=${WT_BG_GLM:-${VL_BG_GLM:-99}}
WT_BG_GLM_PEAK=${WT_BG_GLM_PEAK:-${VL_BG_GLM_PEAK:-88}}
WT_BG_AGENTS=${WT_BG_AGENTS:-${VL_BG_AGENTS:-${VL_BG_DURATION:-60}}}
WT_BG_CTX=${WT_BG_CTX:-${VL_BG_CTX:-238}}
WT_BG_SYS=${WT_BG_SYS:-${VL_BG_LINES:-240}}
WT_BG_SYS2=${WT_BG_SYS2:-${VL_BG_DURATION:-60}}

CAP_L=$'\xee\x82\xb6'   # U+E0B6 left rounded cap
CAP_R=$'\xee\x82\xb4'   # U+E0B4 right rounded cap
SEP=$'\xee\x82\xb0'     # U+E0B0 powerline separator

bg() {
  [[ -n "$1" ]] || return 0
  if [[ "${1#*,}" != "$1" ]]; then
    local IFS=','; set -- $1; printf '\033[48;2;%s;%s;%sm' "$1" "$2" "$3"
  else printf '\033[48;5;%sm' "$1"; fi
}
fg() {
  [[ -n "$1" ]] || return 0
  if [[ "${1#*,}" != "$1" ]]; then
    local IFS=','; set -- $1; printf '\033[38;2;%s;%s;%sm' "$1" "$2" "$3"
  else printf '\033[38;5;%sm' "$1"; fi
}
bg_var() {
  [[ -n "$2" ]] || { printf -v "$1" '%s' ''; return 0; }
  if [[ "${2#*,}" != "$2" ]]; then
    local IFS=','; set -- "$1" $2; printf -v "$1" '\033[48;2;%s;%s;%sm' "$2" "$3" "$4"
  else printf -v "$1" '\033[48;5;%sm' "$2"; fi
}
fg_var() {
  [[ -n "$2" ]] || { printf -v "$1" '%s' ''; return 0; }
  if [[ "${2#*,}" != "$2" ]]; then
    local IFS=','; set -- "$1" $2; printf -v "$1" '\033[38;2;%s;%s;%sm' "$2" "$3" "$4"
  else printf -v "$1" '\033[38;5;%sm' "$2"; fi
}

pct_color() {
  local p=${1:-0}
  if   (( p >= 75 )); then printf '%s' "$VL_FG_HOT"
  elif (( p >= 50 )); then printf '%s' "$VL_FG_WARN"
  else                     printf '%s' "$VL_FG_OK"; fi
}

quota_pct_color() {
  local p=${1%.*}
  : ${p:=0}
  if   (( p >= 100 )); then printf '%s' "$RED_BOLD"
  elif (( p >= 80 ));  then printf '%s' "$RED"
  elif (( p >= 50 ));  then printf '%s' "$YELLOW"
  elif (( p >= 30 ));  then printf '%s' "$BLUE"
  else                      printf '%s' "$GREEN"
  fi
}

quota_pct_color_var() {
  local _p=${2%.*}
  : ${_p:=0}
  if   (( _p >= 100 )); then printf -v "$1" '%s' "$RED_BOLD"
  elif (( _p >= 80 ));  then printf -v "$1" '%s' "$RED"
  elif (( _p >= 50 ));  then printf -v "$1" '%s' "$YELLOW"
  elif (( _p >= 30 ));  then printf -v "$1" '%s' "$BLUE"
  else                       printf -v "$1" '%s' "$GREEN"
  fi
}

fmt_glm_countdown() {
  local reset_ms=$1
  if [[ -z "$reset_ms" || "$reset_ms" == "null" || "$reset_ms" == "0" ]]; then
    printf '0m'
    return
  fi
  local reset_s=$(( reset_ms / 1000 ))
  local diff_s=$(( reset_s - ${NOW_SEC_RENDER:-$(date +%s)} ))
  if (( diff_s <= 0 )); then printf '0m'; return; fi
  local d=$(( diff_s / 86400 )) h=$(( (diff_s % 86400) / 3600 )) m=$(( (diff_s % 3600) / 60 ))
  if (( d > 0 )); then printf '%dd%dh' "$d" "$h"
  elif (( h > 0 )); then printf '%dh%dm' "$h" "$m"
  else printf '%dm' "$m"
  fi
}

fmt_glm_countdown_var() {
  local _rms=$2
  if [[ -z "$_rms" || "$_rms" == "null" || "$_rms" == "0" ]]; then
    printf -v "$1" '0m'
    return
  fi
  local _rs=$(( _rms / 1000 ))
  local _ds=$(( _rs - ${NOW_SEC_RENDER:-$(date +%s)} ))
  if (( _ds <= 0 )); then printf -v "$1" '0m'; return; fi
  local _d=$(( _ds / 86400 )) _h=$(( (_ds % 86400) / 3600 )) _m=$(( (_ds % 3600) / 60 ))
  if (( _d > 0 )); then printf -v "$1" '%dd%dh' "$_d" "$_h"
  elif (( _h > 0 )); then printf -v "$1" '%dh%dm' "$_h" "$_m"
  else printf -v "$1" '%dm' "$_m"
  fi
}

GLM_5H_PCT="" ; GLM_W_PCT="" ; GLM_LEVEL="" ; GLM_PILL_OUT="" ; GLM_PILL_BG=""
CODEX_WEEKLY_REMAINING_PCT="" ; CODEX_WEEKLY_USED_PCT="" ; CODEX_WEEKLY_RESET_AT="" ; CODEX_PILL_OUT=""
CODEX_ACTIVE_ACCOUNT="" ; CODEX_5H_USED_PCT="" ; CODEX_AVAIL_SEATS="" ; CODEX_TOTAL_SEATS="" ; CODEX_FREE_AVAIL_SEATS="" ; CODEX_FREE_TOTAL_SEATS=""
GROK_WEEKLY_USED_PCT="" ; GROK_WEEKLY_RESET_AT="" ; GROK_PILL_OUT=""
GROK_BOT_USED_PCT="" ; GROK_BOT_RESET_AT="" ; GROK_BOT_OUT=""
DEVIN_1D_USED_PCT="" ; DEVIN_7D_USED_PCT="" ; DEVIN_AVAIL_SEATS="" ; DEVIN_TOTAL_SEATS="" ; DEVIN_BALANCE_USD="" ; DEVIN_PILL_OUT=""
S1_BG=() ; S1_TX=() ; S2_BG=() ; S2_TX=() ; S3_BG=() ; S3_TX=()
push_seg() {  # $1=line-no $2=bg $3=text
  eval "S${1}_BG[\${#S${1}_BG[@]}]=\$2 ; S${1}_TX[\${#S${1}_TX[@]}]=\$3"
}

render_range_var() {  # render RB/RT[$2..$3] as one row → variable $1
  local _out_var=$1 s=$2 e=$3 i out t b rebg _fg_b _bg_b _bg_next _fg_text
  if [[ "$WT_STYLE" == "lean" ]]; then
    out=""
    for ((i=s; i<=e; i++)); do
      fg_var _fg_b "${RB[i]}"
      out+="${RST}${_fg_b}${RT[i]}"
      (( i < e )) && out+="${RST}  "
    done
    printf -v "$_out_var" '%s' "${out}${RST}"
    return 0
  fi
  fg_var _fg_text "$VL_FG_TEXT"
  fg_var _fg_b "${RB[s]}"
  out="${RST}${_fg_b}${CAP_L}"
  for ((i=s; i<=e; i++)); do
    b=${RB[i]} ; t=${RT[i]}
    bg_var _bg_b "$b"
    rebg="${RST}${_bg_b}${_fg_text}"
    t=${t//"$RST"/$rebg}
    out+="${_bg_b}${_fg_text} ${t} "
    if (( i < e )); then
      bg_var _bg_next "${RB[i+1]}"
      fg_var _fg_b "$b"
      out+="${RST}${_bg_next}${_fg_b}${SEP}"
    fi
  done
  fg_var _fg_b "${RB[e]}"
  printf -v "$_out_var" '%s' "${out}${RST}${_fg_b}${CAP_R}${RST}"
}

render_range() {  # render RB/RT[$1..$2] as one row → stdout
  local _rr_out=""
  render_range_var _rr_out "$1" "$2"
  printf '%s' "$_rr_out"
}

render_line_var() {  # $1=var-name $2=line-no (empty if no segments)
  eval "RB=( \${S${2}_BG[@]+\"\${S${2}_BG[@]}\"} ) ; RT=( \${S${2}_TX[@]+\"\${S${2}_TX[@]}\"} )"
  local n=${#RB[@]}
  if (( n == 0 )); then
    printf -v "$1" '%s' ''
    return 0
  fi
  render_range_var "$1" 0 $((n-1))
}

render_line() {  # $1=line-no → stdout (empty if no segments)
  local _rl_out=""
  render_line_var _rl_out "$1"
  printf '%s' "$_rl_out"
}

seg_widths() {  # NUL-separated texts on stdin → one visible width per line
  perl -CSDA -0 -ne '
    sub cw {
      my $o = shift;
      return 0 if $o == 0x200D
                || ($o >= 0x0300 && $o <= 0x036F)
                || ($o >= 0x200B && $o <= 0x200F)
                || ($o >= 0xFE00 && $o <= 0xFE0F)
                || ($o >= 0x1F3FB && $o <= 0x1F3FF);
      return 2 if ($o >= 0x1100 && $o <= 0x115F)
                || ($o >= 0x2E80 && $o <= 0x303E)
                || ($o >= 0x3041 && $o <= 0x33FF)
                || ($o >= 0x3400 && $o <= 0x4DBF)
                || ($o >= 0x4E00 && $o <= 0x9FFF)
                || ($o >= 0xA000 && $o <= 0xA4CF)
                || ($o >= 0xAC00 && $o <= 0xD7A3)
                || ($o >= 0xF900 && $o <= 0xFAFF)
                || ($o >= 0xFE30 && $o <= 0xFE4F)
                || ($o >= 0xFF00 && $o <= 0xFF60)
                || ($o >= 0xFFE0 && $o <= 0xFFE6)
                || ($o >= 0x1F300 && $o <= 0x1F9FF)
                || ($o >= 0x20000 && $o <= 0x2FFFD)
                || ($o >= 0x30000 && $o <= 0x3FFFD);
      return 1;
    }
    chomp;
    s/\e\[[0-9;]*[a-zA-Z]//g;
    my $w = 0;
    $w += cw(ord($_)) for split //;
    print "$w\n";
  '
}
# ----- end pill rendering layer -----

input=""
IFS= read -r -d '' input || true
NOW_SEC_RENDER=$(date +%s)
jqr() { jq -r "$1" <<<"$input" 2>/dev/null; }

probe_cols() {
  [[ -n "${WT_FORCE_COLS:-}" ]] && { printf '%s' "$WT_FORCE_COLS"; return; }
  [[ "${COLUMNS:-}" =~ ^[0-9]+$ ]] && (( COLUMNS > 0 )) && { printf '%s' "$COLUMNS"; return; }
  local pid=$$ i tty="" tty_ts=0 size="" _rows tty_memo="$CACHE_DIR/tty-${PPID:-0}.memo"
  if [[ -f "$tty_memo" ]]; then
    read -r tty_ts tty < "$tty_memo" 2>/dev/null || true
    [[ "${tty_ts:-}" =~ ^[0-9]+$ ]] || tty_ts=0
    if (( NOW_SEC_RENDER >= tty_ts && NOW_SEC_RENDER - tty_ts < 60 )) && [[ -n "$tty" && -e "/dev/$tty" ]]; then
      read -r _rows size < <(stty size < "/dev/$tty" 2>/dev/null) || true
      [[ -n "${size:-}" && "$size" -gt 0 ]] 2>/dev/null && { printf '%s' "$size"; return; }
    fi
  fi
  for i in 1 2 3 4 5 6 7 8; do
    read -r pid tty < <(ps -o ppid=,tty= -p "$pid" 2>/dev/null) || true
    [[ -z "$pid" || "$pid" == "0" ]] && break
    [[ -z "$tty" || "$tty" == "??" || "$tty" == "?" ]] && continue
    read -r _rows size < <(stty size < "/dev/$tty" 2>/dev/null) || true
    if [[ -n "${size:-}" && "$size" -gt 0 ]] 2>/dev/null; then
      printf '%s %s\n' "$NOW_SEC_RENDER" "$tty" > "$tty_memo" 2>/dev/null || true
      printf '%s' "$size"
      return
    fi
  done
  tput cols 2>/dev/null || true
}

fit_to_cols() {
  # Pass through if visual width <= max, else truncate with ellipsis.
  # ANSI escapes count as zero-width. Per-codepoint width:
  #   0 — combining marks, ZWJ, variation selectors, skin-tone modifiers
  #   2 — Hangul Jamo, CJK, fullwidth, emoji
  #   1 — everything else (incl. block elements U+2580–259F)
  perl -CSDA -e '
    sub cw {
      my $o = shift;
      return 0 if $o == 0x200D
                || ($o >= 0x0300 && $o <= 0x036F)
                || ($o >= 0x200B && $o <= 0x200F)
                || ($o >= 0xFE00 && $o <= 0xFE0F)
                || ($o >= 0x1F3FB && $o <= 0x1F3FF);
      return 2 if ($o >= 0x1100 && $o <= 0x115F)
                || ($o >= 0x2E80 && $o <= 0x303E)
                || ($o >= 0x3041 && $o <= 0x33FF)
                || ($o >= 0x3400 && $o <= 0x4DBF)
                || ($o >= 0x4E00 && $o <= 0x9FFF)
                || ($o >= 0xA000 && $o <= 0xA4CF)
                || ($o >= 0xAC00 && $o <= 0xD7A3)
                || ($o >= 0xF900 && $o <= 0xFAFF)
                || ($o >= 0xFE30 && $o <= 0xFE4F)
                || ($o >= 0xFF00 && $o <= 0xFF60)
                || ($o >= 0xFFE0 && $o <= 0xFFE6)
                || ($o >= 0x1F300 && $o <= 0x1F9FF)
                || ($o >= 0x20000 && $o <= 0x2FFFD)
                || ($o >= 0x30000 && $o <= 0x3FFFD);
      return 1;
    }
    my ($max, $text) = @ARGV;
    my $stripped = $text;
    $stripped =~ s/\e\[[0-9;]*[a-zA-Z]//g;
    my $w = 0;
    for my $c (split //, $stripped) {
      $w += cw(ord($c));
    }
    if ($w <= $max) { print $text; exit; }
    my $vis = 0;
    my $out = "";
    while ($text =~ /\G(\e\[[0-9;]*[a-zA-Z]|.)/gs) {
      my $tok = $1;
      if ($tok =~ /^\e/) { $out .= $tok; next; }
      my $tw = cw(ord($tok));
      last if $vis + $tw > $max - 1;
      $out .= $tok;
      $vis += $tw;
    }
    $out .= "\x{2026}\e[0m";
    print $out;
  ' -- "$1" "$2"
}

fit_and_print_lines() {
  local _max=$1 _l _r _pre _params _b _all_fit=1 _old_lc="${LC_ALL-}" _had_lc=0
  shift
  [[ "${LC_ALL+x}" == "x" ]] && _had_lc=1
  LC_ALL=C
  for _l in "$@"; do
    _r="$_l" ; _b=0
    while [[ "$_r" == *$'\033['* ]]; do
      _pre="${_r%%$'\033['*}"
      _b=$(( _b + ${#_pre} ))
      _r="${_r#*$'\033['}"
      if [[ "$_r" != *[a-zA-Z]* ]]; then _all_fit=0; break 2; fi
      _params="${_r%%[a-zA-Z]*}"
      if [[ "$_params" == *[^0-9\;]* ]]; then _all_fit=0; break 2; fi
      _r="${_r#*[a-zA-Z]}"
    done
    _b=$(( _b + ${#_r} ))
    if (( _b > _max )); then
      _all_fit=0
      break
    fi
  done
  if (( _had_lc )); then LC_ALL="$_old_lc"; else unset LC_ALL; fi
  if (( _all_fit )); then
    for _l in "$@"; do printf '%s\n' "$_l"; done
    return 0
  fi
  perl -CSDA -e '
    sub cw {
      my $o = shift;
      return 0 if $o == 0x200D
                || ($o >= 0x0300 && $o <= 0x036F)
                || ($o >= 0x200B && $o <= 0x200F)
                || ($o >= 0xFE00 && $o <= 0xFE0F)
                || ($o >= 0x1F3FB && $o <= 0x1F3FF);
      return 2 if ($o >= 0x1100 && $o <= 0x115F)
                || ($o >= 0x2E80 && $o <= 0x303E)
                || ($o >= 0x3041 && $o <= 0x33FF)
                || ($o >= 0x3400 && $o <= 0x4DBF)
                || ($o >= 0x4E00 && $o <= 0x9FFF)
                || ($o >= 0xA000 && $o <= 0xA4CF)
                || ($o >= 0xAC00 && $o <= 0xD7A3)
                || ($o >= 0xF900 && $o <= 0xFAFF)
                || ($o >= 0xFE30 && $o <= 0xFE4F)
                || ($o >= 0xFF00 && $o <= 0xFF60)
                || ($o >= 0xFFE0 && $o <= 0xFFE6)
                || ($o >= 0x1F300 && $o <= 0x1F9FF)
                || ($o >= 0x20000 && $o <= 0x2FFFD)
                || ($o >= 0x30000 && $o <= 0x3FFFD);
      return 1;
    }
    sub fit_one {
      my ($max, $text) = @_;
      my $stripped = $text;
      $stripped =~ s/\e\[[0-9;]*[a-zA-Z]//g;
      my $w = 0;
      for my $c (split //, $stripped) {
        $w += cw(ord($c));
      }
      return $text if $w <= $max;
      my $vis = 0;
      my $out = "";
      while ($text =~ /\G(\e\[[0-9;]*[a-zA-Z]|.)/gs) {
        my $tok = $1;
        if ($tok =~ /^\e/) { $out .= $tok; next; }
        my $tw = cw(ord($tok));
        last if $vis + $tw > $max - 1;
        $out .= $tok;
        $vis += $tw;
      }
      return $out . "\x{2026}\e[0m";
    }
    my $max = shift @ARGV;
    for my $line (@ARGV) {
      print fit_one($max, $line), "\n";
    }
  ' -- "$_max" "$@"
}

# Small text caches use forkless Bash reads for regular files, falling back to cat for FIFOs/special files.
read_widget() {
  local _widget_file="$CACHE_DIR/$2" _widget_value=""
  if [[ -f "$_widget_file" && -r "$_widget_file" ]]; then
    IFS= read -r -d '' _widget_value < "$_widget_file" || true
    while [[ "$_widget_value" == *$'\n' ]]; do _widget_value="${_widget_value%$'\n'}"; done
  elif [[ -e "$_widget_file" ]]; then
    _widget_value=$(cat "$_widget_file" || printf '%s' "$3")
  else
    _widget_value=$3
  fi
  printf -v "$1" '%s' "$_widget_value"
} 2>/dev/null

# Conditional widgets (read early so they can prefix line1 — most visible spot)
read_widget runaway runaway.txt ''

# ----- Line 1 (batch parse stdin JSON in a single jq invocation) -----
_in_fields=$(jq -r '
  def clean_str: tostring | gsub("[\u0000-\u001f\u007f]"; "");
  def num_or_zero: if type == "number" and isfinite then . else 0 end;
  [
    (try ((.model.display_name // (if (.model | type) == "string" then .model else "?" end)) | clean_str) catch "?"),
    (try ((.model.id // (if (.model | type) == "string" then .model else "" end)) | clean_str) catch ""),
    (try ((.effort.level // "") | clean_str) catch ""),
    (try ((.transcript_path // "") | clean_str) catch ""),
    (try (.cost.total_cost_usd | num_or_zero) catch 0),
    (try ((.workspace.current_dir // .cwd // "") | clean_str) catch ""),
    (try ((.session_id // "") | clean_str) catch ""),
    (try (.context_window.used_percentage | num_or_zero) catch 0),
    (try (.context_window.context_window_size | num_or_zero | floor) catch 0),
    (try (((.context_window.current_usage.input_tokens | num_or_zero) + (.context_window.current_usage.cache_creation_input_tokens | num_or_zero) + (.context_window.current_usage.cache_read_input_tokens | num_or_zero)) | floor) catch 0),
    "END"
  ] | map(tostring) | join("\u001f")' <<<"$input" 2>/dev/null) || _in_fields=""
if [[ -n "$_in_fields" ]]; then
  IFS=$'\037' read -r model_name model_id effort_level transcript_path session_cost_usd cwd session_id ctx_used_pct ctx_size ctx_used_tokens _in_end <<<"$_in_fields"
else
  model_name="?" ; model_id="" ; effort_level="" ; transcript_path=""
  session_cost_usd=0 ; cwd="" ; session_id=""
  ctx_used_pct=0 ; ctx_size=0 ; ctx_used_tokens=0
fi
model_name="${model_name% (*)}"
case "$model_name" in
  claude-opus-5-5*) model_name="Opus 5.5" ;;
  claude-opus-5-6*|opus|opus\[1m\]) model_name="Opus 5.6" ;;
  claude-fable-5-1*|fable|fable\[1m\]) model_name="Fable 5.1" ;;
  claude-fable-5*) model_name="Fable 5" ;;
  claude-sonnet-5-5*|sonnet|sonnet\[1m\]) model_name="Sonnet 5.5" ;;
  claude-haiku-5-5*|haiku) model_name="Haiku 5.5" ;;
esac

safe_session_id=""
if [[ "$session_id" =~ ^[A-Za-z0-9._-]+$ && "$session_id" != "." && "$session_id" != ".." ]]; then
  safe_session_id="$session_id"
fi

if [[ ( -z "$transcript_path" || ! -f "$transcript_path" ) && -n "$safe_session_id" ]]; then
  shopt -s nullglob
  _tp_cand=("${CLAUDE_CONFIG_DIR:-$HOME/.claude}/projects"/*/"${safe_session_id}.jsonl" "$HOME/.claude"*/projects/*/"${safe_session_id}.jsonl")
  shopt -u nullglob
  (( ${#_tp_cand[@]} > 0 )) && transcript_path="${_tp_cand[0]}"
fi

# Compute the uncached transcript widgets from a shared suffix. Count raw lines
# before discarding invalid JSON so both windows match their original tail ranges.
transcript_recent() {
  local lines=200
  [[ -z "$tps_data" ]] && lines=2000
  if (( t_size > 4194304 )); then
    tail -c 4194304 "$transcript_path" 2>/dev/null | tail -n +2 | tail -n "$lines"
  else
    tail -n "$lines" "$transcript_path" 2>/dev/null
  fi | jq -Rnr --arg info "${_tp_info:+1}" --arg hit "${cache_data:+1}" --arg tps "${tps_data:+1}" '
    def model_info:
      def cmd_eff:
        if test("<local-command-stdout>Set effort level to ultracode") then "xhigh"
        elif test("<local-command-stdout>Set effort level to (low|medium|high|xhigh|max)\\b") then
          (capture("<local-command-stdout>Set effort level to (?<lvl>low|medium|high|xhigh|max)\\b") | .lvl)
        elif test("<local-command-stdout>Set model to [^<]* with `(low|medium|high|xhigh|max)` effort") then
          (capture("<local-command-stdout>Set model to [^<]* with `(?<lvl>low|medium|high|xhigh|max)` effort") | .lvl)
        elif test("<local-command-stdout>[^\n<]*Effort stays (low|medium|high|xhigh|max)\\b") then
          (capture("<local-command-stdout>[^\n<]*Effort stays (?<lvl>low|medium|high|xhigh|max)\\b") | .lvl)
        else empty end;
      def model_tag_eff:
        if test(":(low|medium|high|xhigh|max)$") then
          (capture(":(?<lvl>low|medium|high|xhigh|max)$") | .lvl)
        elif test("\\((low|medium|high|xhigh|max)\\)$") then
          (capture("\\((?<lvl>low|medium|high|xhigh|max)\\)$") | .lvl)
        else null end;
      . as $rows
      | ([$rows[] | select(.type == "assistant" and .message.usage and (.message.model // "<synthetic>") != "<synthetic>")] | last) as $m
      | ([
          $rows[] |
          if .type == "assistant" and .message.usage and (.message.model // "<synthetic>") != "<synthetic>" then
            ((.requestedModel // .message.model // "") | model_tag_eff) as $tag
            | (.perTurnEffort // $tag // .effort // empty)
          elif .type == "user" and (.message.content | type) == "string" and (.message.content | contains("<local-command-stdout>")) then
            (.message.content | cmd_eff)
          else empty end
        ] | last // "") as $eff
      | if $m == null then
          [ "", "", $eff, 0, 0, 0, "END" ]
        else
          ($m.requestedModel // $m.message.model // "?") as $mid
          | ($mid
              | if startswith("claude-opus-5-6") or . == "opus[1m]" or . == "opus" then "Opus 5.6"
                elif startswith("claude-opus-5-5") then "Opus 5.5"
                elif startswith("claude-fable-5-1") or . == "fable[1m]" or . == "fable" then "Fable 5.1"
                elif startswith("claude-fable-5") then "Fable 5"
                elif startswith("claude-sonnet-5-5") or . == "sonnet[1m]" or . == "sonnet" then "Sonnet 5.5"
                elif startswith("claude-haiku-5-5") or . == "haiku" then "Haiku 5.5"
                else . end) as $mname
          | (($m.message.usage.input_tokens // 0) + ($m.message.usage.cache_creation_input_tokens // 0) + ($m.message.usage.cache_read_input_tokens // 0)) as $used
          | (if ($mid | test("gemini")) then 1048576 else 1000000 end) as $win
          | [ $mname, $mid, $eff, ($used * 100 / $win | floor), $win, $used, "END" ]
        end
      | map(tostring) | join("\u001f");
    def cache_hit:
      [.[] | select(.message.usage and .timestamp)]
      | sort_by(.timestamp) | last as $m
      | if $m == null then "none" else
          $m.message.usage as $u
          | ($u.cache_read_input_tokens // 0) as $cr
          | ($u.cache_creation_input_tokens // 0) as $cw
          | ($u.input_tokens // 0) as $it
          | ($cr + $cw + $it) as $tot
          | ($m.timestamp | sub("\\.[0-9]+Z$"; "Z") | fromdateiso8601) as $last_ts
          | "\((if $tot > 0 then ($cr * 100 / $tot | floor) else -1 end)) \($last_ts)"
        end;
    def output_speed:
      def ep: (if endswith("Z") then rtrimstr("Z") else sub("Z$"; "") end) | split(".")
        | ((.[0] + "Z") | fromdateiso8601) + (("0." + (.[1] // "0")) | tonumber);
      def med: sort | if length == 0 then null
        elif length % 2 == 1 then .[length / 2 | floor]
        else (.[length / 2 - 1] + .[length / 2]) / 2 end;
      reduce (.[] | select(.timestamp)) as $e ({req: null, m: {}, order: []};
          if $e.type == "user" then .req = ($e.timestamp | ep)
          elif $e.type == "assistant" and ($e.message.id // "") != ""
               and ($e.message.model // "<synthetic>") != "<synthetic>" then
            ($e.timestamp | ep) as $t | $e.message.id as $id
            | (if .m[$id] == null
               then .m[$id] = {model: $e.message.model, start: .req, end: $t, out: 0,
                   first: $t, think: ($e.thinkingDurationMs // null),
                   block: ($e.message.content | if type == "array" then (.[0].type // null) else null end)}
                 | .order += [$id]
               else . end)
            | .m[$id].end = ([.m[$id].end, $t] | max)
            | .m[$id].out = ([.m[$id].out, ($e.message.usage.output_tokens // 0)] | max)
          else . end)
      | . as $s | [$s.order[] | $s.m[.]]
      | if length == 0 then "none" else
          (last.model) as $cur
          | ($cur | startswith("gpt-")) as $gpt
          # <200 tokens is mostly time-to-first-token, which would drag the median down.
          | [.[] | select(.model == $cur and .start != null and .out >= 200)
              | .d = (.end - .start) | select(.d > 0.5 and .d <= 900)] as $ok
          | ([$ok[] | .out / .d] | .[-5:]) as $e2e
          | ([$ok[] | select(($gpt | not) and .block == "thinking" and (.think // 0) >= 2)
              | (.first - .think / 1000) as $tf
              | select($tf >= .start and .end > $tf)
              | {dec: (.out / (.end - $tf)), ttft: ($tf - .start)}] | .[-5:]) as $dt
          # GPT 即使記錄到 2ms 以上，也可能整包落筆，不能拿最後零點幾秒當生成時間。
          | ([$ok[] | select(.block == "thinking" and ($gpt or (.think // 0) < 2))
              | (.first - .start) | select(. >= 0)] | .[-5:]) as $bt
          | [ (if ($e2e | length) < 2 then "--" else ($e2e | med | floor) end),
              (if ($dt | length) == 0 then "-" else ([$dt[].dec] | med | floor) end),
              (if ($dt | length) > 0 then ([$dt[].ttft] | med)
               elif ($bt | length) > 0 then ($bt | med) else "-" end),
              (if ($dt | length) > 0 then ([$dt[].dec] | med | floor)
               elif ($bt | length) > 0 and ($e2e | length) > 0 then ($e2e | med | floor) else "-" end) ]
          | map(tostring) | join(" ")
        end;
    # Parse failures act like null rows but still occupy a slot in the window.
    [inputs | try fromjson catch null] as $rows
    | (if $tps == "" then (try ($rows | output_speed) catch "") else "" end) as $speed
    | (if $info == "" or $hit == "" then $rows[-200:] else [] end) as $recent
    | (if $hit == "" then (try ($recent | cache_hit) catch "") else "" end) as $health
    | (if $info == "" then (try ($recent | model_info) catch "") else "" end) as $model
    | "\($speed)\n\($health)\n\($model)\nEND"
  ' 2>/dev/null
}

# Read active session effort from transcript so /effort changes override static settings.json.
t_stat="" ; t_mtime=0 ; t_size=0
_tp_eff=""
if [[ -n "$transcript_path" && -f "$transcript_path" ]]; then
  if [[ "$OSTYPE" == linux* ]]; then
    t_stat=$(stat -L -c '%Y %s' -- "$transcript_path" 2>/dev/null)
  else
    t_stat=$(stat -L -f '%m %z' "$transcript_path" 2>/dev/null)
  fi
  read -r t_mtime t_size <<<"${t_stat:-0 0}"
  tp_info_memo="$CACHE_DIR/tp-info-${transcript_path##*/}.memo"
  _tp_info=""
  _tp_m_stat="" ; _tp_m_data=""
  if [[ -n "$t_stat" && -f "$tp_info_memo" ]]; then
    { read -r _tp_m_stat; read -r _tp_m_data; } < "$tp_info_memo" 2>/dev/null || true
    [[ "$_tp_m_stat" == "$t_stat" ]] && _tp_info="$_tp_m_data"
  fi
  cache_memo="$CACHE_DIR/cache2-widget-${transcript_path##*/}.memo"
  cache_data=""
  memo_mtime=0 ; memo_size=0 ; memo_calc_ts=0 ; memo_data=""
  if [[ -n "$t_stat" && -f "$cache_memo" ]]; then
    { read -r memo_mtime memo_size memo_calc_ts; read -r memo_data; } < "$cache_memo" 2>/dev/null || true
    [[ "${memo_calc_ts:-}" =~ ^[0-9]+$ ]] || memo_calc_ts=0
    if [[ "$memo_mtime $memo_size" == "$t_stat" ]] \
       || (( t_size > 65536 && NOW_SEC_RENDER >= memo_calc_ts && NOW_SEC_RENDER - memo_calc_ts < 10 )); then
      cache_data="$memo_data"
    fi
  fi
  # 改用新快取名稱，避免未更新的 transcript 繼續顯示舊算法的高數字。
  tps_memo="$CACHE_DIR/tps3-widget-${transcript_path##*/}.memo"
  tps_data=""
  tps_m_mtime=0 ; tps_m_size=0 ; tps_m_calc_ts=0 ; tps_memo_data=""
  if [[ -n "$t_stat" && -f "$tps_memo" ]]; then
    { read -r tps_m_mtime tps_m_size tps_m_calc_ts; read -r tps_memo_data; } < "$tps_memo" 2>/dev/null || true
    [[ "${tps_m_calc_ts:-}" =~ ^[0-9]+$ ]] || tps_m_calc_ts=0
    if [[ "$tps_m_mtime $tps_m_size" == "$t_stat" ]] \
       || (( ${t_size:-0} > 65536 && NOW_SEC_RENDER >= tps_m_calc_ts && NOW_SEC_RENDER - tps_m_calc_ts < 10 )); then
      tps_data="$tps_memo_data"
    fi
  fi
  hit_and_ts=""
  if [[ -z "$_tp_info" || -z "$cache_data" || -z "$tps_data" ]]; then
    _recent=$(transcript_recent)
    if [[ -n "$_recent" ]]; then
      _recent="${_recent%$'\n'END}"
      if [[ -z "$tps_data" ]]; then
        tps_data="${_recent%%$'\n'*}"
        if [[ -n "$t_stat" && -n "$tps_data" && -d "$CACHE_DIR" ]]; then
          memo_tmp=$(mktemp "$CACHE_DIR/.tps-widget.XXXXXX" 2>/dev/null) &&
            printf '%s %s\n%s\n' "$t_stat" "$NOW_SEC_RENDER" "$tps_data" > "$memo_tmp" &&
            mv "$memo_tmp" "$tps_memo"
        fi
      fi
      _recent="${_recent#*$'\n'}"
      hit_and_ts="${_recent%%$'\n'*}"
      if [[ -z "$_tp_info" ]]; then
        _tp_info="${_recent#*$'\n'}"
        if [[ -n "$t_stat" && -n "$_tp_info" && -d "$CACHE_DIR" ]]; then
          memo_tmp=$(mktemp "$CACHE_DIR/.tp-info.XXXXXX" 2>/dev/null) &&
            printf '%s\n%s\n' "$t_stat" "$_tp_info" > "$memo_tmp" &&
            mv "$memo_tmp" "$tp_info_memo"
        fi
      fi
    fi
  fi
  if [[ -n "$_tp_info" ]]; then
    IFS=$'\037' read -r _tp_mname _tp_mid _tp_eff _tp_pct _tp_win _tp_used _tp_end <<<"$_tp_info"
    if [[ "$model_name" == "?" && -n "$_tp_mname" ]]; then
      model_name="$_tp_mname"
      model_id="$_tp_mid"
      ctx_used_pct="$_tp_pct"
      ctx_size="$_tp_win"
      ctx_used_tokens="$_tp_used"
    fi
    [[ -n "$_tp_eff" ]] && effort_level="$_tp_eff"
  fi
fi
if [[ -z "${_tp_eff:-}" ]]; then
  if [[ "${model_id:-$model_name}" =~ :(low|medium|high|xhigh|max)$ ]]; then
    effort_level="${BASH_REMATCH[1]}"
  elif [[ "${model_id:-$model_name}" =~ \((low|medium|high|xhigh|max)\)$ ]]; then
    effort_level="${BASH_REMATCH[1]}"
  fi
fi

if [[ "${session_cost_usd:-0}" == "0" && -n "${HC_TERMINAL_ID:-}" && -n "$session_id" ]]; then
  _prev_term_json="${HERDR_APP_HOME:-$HOME/.config/herdr-app}/data/cc-status/${HC_TERMINAL_ID//\//_}.json"
  if [[ -f "$_prev_term_json" ]]; then
    _prev_cost=$(jq -r --arg sid "$session_id" 'select(.session_id == $sid) | .lines[0][]?.spans[]?.text | select(startswith("$")) | ltrimstr("$")' "$_prev_term_json" 2>/dev/null | head -n 1)
    [[ "$_prev_cost" =~ ^[0-9.]+$ ]] && session_cost_usd="$_prev_cost"
  fi
fi

# cache health: last-turn hit% + idle minutes + compact count
cache_hit_fmt=""
hit=""
idle_ts=""
compactions=0
if [[ -n "$transcript_path" && -f "$transcript_path" ]]; then
  if [[ -z "$cache_data" ]]; then
    prev_compactions=0
    if [[ -n "$memo_data" && "$memo_data" != "none" ]]; then
      read -r _ _ prev_compactions <<<"$memo_data"
    fi
    if (( memo_size > 0 && t_size >= memo_size )) && [[ "$prev_compactions" =~ ^[0-9]+$ ]]; then
      comp_base=$prev_compactions
      comp_offset=$memo_size
      comp_span=$(( t_size - memo_size ))
    else
      comp_base=0
      comp_offset=0
      comp_span=$t_size
    fi
    if (( comp_span <= 0 )); then
      delta_comp=0
    else
      delta_comp=$(perl -e '
        open F, "<", $ARGV[0] or exit;
        seek F, $ARGV[1], 0;
        $r = $ARGV[2]; $c = 0;
        while ($r > 0 && defined($l = <F>)) {
          if (length($l) > $r) { $l = substr($l, 0, $r); $r = 0; }
          else { $r -= length($l); }
          $c++ if index($l, "\"compact_boundary\"") >= 0;
        }
        print "$c\n";
      ' "$transcript_path" "$comp_offset" "$comp_span" 2>/dev/null || echo 0)
    fi
    compactions=$(( comp_base + ${delta_comp:-0} ))
    if [[ -n "$hit_and_ts" && "$hit_and_ts" != "none" ]]; then
      cache_data="$hit_and_ts $compactions"
    else
      cache_data="- - $compactions"
    fi
    if [[ -n "$t_stat" && -n "$cache_data" && -d "$CACHE_DIR" ]]; then
      memo_tmp=$(mktemp "$CACHE_DIR/.cache-widget.XXXXXX" 2>/dev/null) &&
        printf '%s %s\n%s\n' "$t_stat" "$NOW_SEC_RENDER" "$cache_data" > "$memo_tmp" &&
        mv "$memo_tmp" "$cache_memo"
    fi
  fi
  if [[ -n "$cache_data" && "$cache_data" != "none" ]]; then
    read -r hit idle_ts compactions <<<"$cache_data"
    : "${compactions:=0}"
    [[ "$hit" == "-" ]] && hit=""
    [[ "$idle_ts" == "-" ]] && idle_ts=""

    if [[ "$hit" == "-1" ]]; then
      cache_hit_fmt="${GRAY}Cache: --${RST}"
    elif [[ -n "$hit" ]]; then
      if   (( hit < 50 )); then hit_color="$RED";    warn="⚠"
      elif (( hit < 90 )); then hit_color="$YELLOW"; warn=""
      else                       hit_color="$GREEN"; warn=""
      fi
      cache_hit_fmt="${GRAY}Cache: ${RST}${hit_color}${warn}${hit}%${RST}"

      if [[ -n "$idle_ts" ]]; then
        idle=$(( NOW_SEC_RENDER - idle_ts ))
        (( idle < 0 )) && idle=0
        idle_min=$(( idle / 60 ))
        if (( idle < 3600 )); then idle_fmt="${idle_min}m"
        else idle_fmt="$(( idle / 3600 ))h$(( (idle % 3600) / 60 ))m"
        fi
        if   (( idle_min >= 50 )); then idle_color="$RED";    idle_warn="⚠ "
        elif (( idle_min >= 30 )); then idle_color="$YELLOW"; idle_warn=""
        else                            idle_color="$GREEN";  idle_warn=""
        fi
        cache_hit_fmt="${cache_hit_fmt} ${idle_color}${idle_warn}${idle_fmt}${RST}"
      fi
      if (( compactions > 0 )); then
        cache_hit_fmt="${cache_hit_fmt} ${GRAY}⧉${RST}${BOLD}${YELLOW}  ${compactions}${RST}"
      fi
    fi
  fi
fi

# output speed: medians over the last 5 responses from the current model.
# GPT 的思考區塊可能整包落筆，thinkingDurationMs 無法證明生成時間；扣掉等待會灌高速度。
# GPT 因此使用含等待的整體速度，等待值只估到第一個思考區塊落筆。
# 其他模型沿用原有 decode 判定；沒有思考區塊時，缺少可用的首 token 時間標記。
# Subagents live in their own transcripts and never reach this file.
tps=""
tps_decode=""
ttft=""
tps_shown=""
tps_fmt=""
if [[ -n "$transcript_path" && -f "$transcript_path" ]]; then
  if [[ -n "$tps_data" && "$tps_data" != "none" ]]; then
    read -r tps tps_decode ttft tps_shown <<<"$tps_data"
    [[ "$tps_decode" =~ ^[0-9]+$ ]] || tps_decode=""
    [[ "$tps_shown" =~ ^[0-9]+$ ]] || tps_shown=""
    if [[ "$ttft" =~ ^[0-9.]+$ ]]; then
      ttft=$(awk -v s="$ttft" 'BEGIN { if (s < 10) printf "%.1f", s; else printf "%d", s + 0.5 }')
    else
      ttft=""
    fi
  fi
  if [[ -n "$tps_shown" ]]; then
    tps_fmt="⚡${tps_shown} t/s"
    [[ -n "$ttft" ]] && tps_fmt="${tps_fmt} ⏱ ${ttft}s"
  fi
fi

printf -v session_cost_fmt '$%.2f' "${session_cost_usd:-0}" 2>/dev/null || session_cost_fmt='$0.00'

# Include the trailing separator in stat output so trimming its newlines yields
# the same memo key as the original stat | tr pipeline on BSD.
stat_memo_key() {
  local _stat_var=$1 _stat_value="" _stat_path
  shift
  # An all-missing set already has the same empty signature.
  for _stat_path in "$@"; do
    [[ -e "$_stat_path" ]] || continue
    if [[ "$OSTYPE" == linux* ]]; then
      _stat_value=$(stat -L -c '%.9Y:%s|' -- "$@" 2>/dev/null)
    else
      _stat_value=$(stat -L -f '%Fm:%z|' "$@" 2>/dev/null)
    fi
    break
  done
  printf -v "$_stat_var" '%s' "${_stat_value//$'\n'/}"
}

git_branch_fmt="⎇ no git"
git_ab_fmt="(no git)"
git_dirty=0
# One porcelain v2 call yields branch, upstream, ahead/behind and dirty marks (single call
# from coralline). GIT_OPTIONAL_LOCKS=0 stops status from refreshing .git/index under
# index.lock, which at a 1s refresh collided with commits run in the same second.
if [[ -n "$cwd" ]] && cd "$cwd" 2>/dev/null; then
  git_key="${cwd//_/__}"
  git_key="${git_key//\//_s_}"
  git_memo="$CACHE_DIR/git-widget-${git_key}.memo"
  git_dir=".git"
  if [[ -f .git ]]; then
    read -r _ git_dir < .git 2>/dev/null || git_dir=".git"
  fi
  stat_memo_key g_stat "$git_dir/HEAD" "$git_dir/index"
  : "${g_stat:=no-git-dir}"
  git_cached=0
  if [[ -f "$git_memo" ]]; then
    g_memo_ts=0 ; g_memo_stat="" ; g_memo_cwd=""
    { read -r g_memo_ts g_memo_stat; read -r g_memo_cwd; IFS=$'\037' read -r git_dirty git_branch_fmt git_ab_fmt; } < "$git_memo" 2>/dev/null || true
    [[ "${g_memo_ts:-}" =~ ^[0-9]+$ ]] || g_memo_ts=0
    if (( NOW_SEC_RENDER >= g_memo_ts && NOW_SEC_RENDER - g_memo_ts < 5 )) && [[ "$g_memo_stat" == "$g_stat" && "$g_memo_cwd" == "$cwd" ]]; then
      git_cached=1
    else
      git_branch_fmt="⎇ no git" ; git_ab_fmt="(no git)" ; git_dirty=0
    fi
  fi
  if (( ! git_cached )); then
    if git_status=$(GIT_OPTIONAL_LOCKS=0 git status --porcelain=v2 --branch 2>/dev/null); then
      # \037, not a tab: read collapses runs of whitespace IFS, so an empty marks field would vanish.
      IFS=$'\037' read -r branch git_marks upstream ahead behind < <(awk '
        /^# branch\.oid /      { oid = substr($3, 1, 7) }
        /^# branch\.head /     { head = $3 }
        /^# branch\.upstream / { up = $3 }
        /^# branch\.ab /       { a = substr($3, 2); b = substr($4, 2) }
        /^[12] / { if (substr($2,1,1) != ".") s=1; if (substr($2,2,1) != ".") m=1 }
        /^u /    { m=1 }
        /^\? /   { u=1 }
        END {
          if (head == "(detached)" || head == "") head = (oid == "(initial)" || oid == "") ? "?" : oid
          printf "%s\037%s\037%s\037%s\037%s\n", head, (s?"+":"") (m?"!":"") (u?"?":""), up, a+0, b+0
        }' <<<"$git_status")
      [[ -n "$git_marks" ]] && git_dirty=1
      git_branch_fmt="⎇ ${branch}${git_marks}"
      if [[ -n "$upstream" ]]; then
        git_ab_fmt=""
        (( ahead > 0 ))  && git_ab_fmt="⇡${ahead}"
        (( behind > 0 )) && git_ab_fmt="${git_ab_fmt}⇣${behind}"
      else
        git_ab_fmt="(no upstream)"
      fi
    fi
    if [[ -d "$CACHE_DIR" ]]; then
      memo_tmp=$(mktemp "$CACHE_DIR/.git-widget.XXXXXX" 2>/dev/null) &&
        printf '%s %s\n%s\n%s\037%s\037%s\n' "$NOW_SEC_RENDER" "$g_stat" "$cwd" "$git_dirty" "$git_branch_fmt" "$git_ab_fmt" > "$memo_tmp" &&
        mv "$memo_tmp" "$git_memo"
    fi
  fi
fi

skill_name=""
skills_json="[]"
if [[ -n "$safe_session_id" ]]; then
  read_widget skill_name "skill-${safe_session_id}.txt" ''
  if [[ -n "$model_id" && "$model_id" != "?" && "$model_id" != "<synthetic>" && -d "$CACHE_DIR" ]]; then
    if model_tmp=$(mktemp "$CACHE_DIR/.model-${safe_session_id}.XXXXXX" 2>/dev/null); then
      printf '%s' "$model_id" > "$model_tmp" 2>/dev/null && mv "$model_tmp" "$CACHE_DIR/model-${safe_session_id}.txt" 2>/dev/null || rm -f "$model_tmp"
    fi
  fi
fi
if [[ -n "$skill_name" ]]; then
  skills_fmt="🪄 $skill_name"
else
  skills_fmt="🪄 -"
fi

count_subagents_inline() {
  local tp="${1:-}"
  [[ -n "$tp" ]] || { subagents_fmt="🤖 -"; return 0; }
  local sub="${tp%.jsonl}/subagents"
  [[ -d "$sub" ]] || { subagents_fmt="🤖 -"; return 0; }
  shopt -s nullglob
  local metas=("$sub"/*.meta.json)
  shopt -u nullglob
  (( ${#metas[@]} )) || { subagents_fmt="🤖 -"; return 0; }
  local matched
  matched=$(command grep -LE '"spawnDepth": ?([2-9]|[1-9][0-9]+)' "${metas[@]}" 2>/dev/null || true)
  if [[ -z "$matched" ]]; then
    subagents_fmt="🤖 -"
    return 0
  fi
  local n=0 _line
  while IFS= read -r _line; do
    [[ -n "$_line" ]] && n=$(( n + 1 ))
  done <<<"$matched"
  if (( n > 0 )); then subagents_fmt="🤖 $n"; else subagents_fmt="🤖 -"; fi
}

subagents_fmt=""
if [[ -x "$SCRIPT_DIR/subagent-count.sh" ]]; then
  count_subagents_inline "$transcript_path"
fi
[[ -n "$subagents_fmt" ]] || subagents_fmt="🤖 ?"

[[ -n "$runaway" ]] && push_seg 1 "$WT_BG_RUNAWAY" "$runaway"
model_pill_text="◆ ${model_name}"
[[ -n "$effort_level" && "$model_name" != *"(${effort_level})" ]] && model_pill_text="${model_pill_text} (${effort_level})"
[[ -n "$tps_fmt" ]] && model_pill_text="${model_pill_text} ${tps_fmt}"
# WT_FG_MODEL: ink for this pill alone, for a light WT_BG_MODEL under a theme whose text is light.
_fg_model=""
[[ -n "${WT_FG_MODEL:-}" ]] && fg_var _fg_model "$WT_FG_MODEL"
push_seg 1 "$WT_BG_MODEL" "${_fg_model}${BOLD}${model_pill_text}${NORM}"
[[ -n "$cache_hit_fmt" ]] && push_seg 1 "$WT_BG_CACHE" "$cache_hit_fmt"
push_seg 1 "$WT_BG_SKILL" "$skills_fmt"
[[ "$subagents_fmt" != "🤖 -" ]] && push_seg 1 "$WT_BG_AGENTS" "$subagents_fmt"
git_seg="$git_branch_fmt"
[[ -n "$git_ab_fmt" ]] && git_seg="${git_seg} ${git_ab_fmt}"
git_bg="$WT_BG_GIT_OK"
(( git_dirty )) && git_bg="$WT_BG_GIT_DIRTY"
push_seg 1 "$git_bg" "${BOLD}${git_seg}${NORM}"
push_seg 1 "$WT_BG_COST" "$session_cost_fmt"

# ----- Line 2: Anthropic quota + vendor balances -----
QUOTA_CACHE_DIR="$HOME/.claude/cache"
ACTIVE_PID=""
[[ -f "$QUOTA_CACHE_DIR/vendor-active-profile" ]] && ACTIVE_PID=$(tr -d '[:space:]' < "$QUOTA_CACHE_DIR/vendor-active-profile" 2>/dev/null || echo "")
[[ "$ACTIVE_PID" =~ ^[0-9a-f]{8}$ ]] || ACTIVE_PID=""

fmt_vendor_balance() {
  local vendor=$1 label=$2 red_thresh=$3 yellow_thresh=$4
  local pid="$ACTIVE_PID"
  if [[ -z "$pid" ]]; then
    local first_json
    first_json=$(ls "$QUOTA_CACHE_DIR/vendor-${vendor}"-[0-9a-f]*.json 2>/dev/null | head -1)
    [[ -n "$first_json" ]] && pid=$(basename "$first_json" .json | sed "s/^vendor-${vendor}-//")
  fi
  [[ -z "$pid" ]] && return
  local json="$QUOTA_CACHE_DIR/vendor-${vendor}-${pid}.json"
  local status="$QUOTA_CACHE_DIR/vendor-${vendor}-${pid}.status"

  if [[ -f "$status" ]]; then
    local reason
    reason=$(head -1 "$status" 2>/dev/null | cut -f2)
    if [[ -n "$label" ]]; then
      printf '%s%s: %s%s' "$RED" "$label" "${reason:-err}" "$RST"
    else
      printf '%s%s%s' "$RED" "${reason:-err}" "$RST"
    fi
    return
  fi

  [[ ! -f "$json" ]] && return

  local balance currency
  balance=$(jq -r '.data.balance // ""' "$json" 2>/dev/null)
  currency=$(jq -r '.data.currency // "USD"' "$json" 2>/dev/null)
  [[ -z "$balance" || "$balance" == "null" ]] && return

  local color
  color=$(awk -v b="$balance" -v r="$red_thresh" -v y="$yellow_thresh" '
  BEGIN {
    if (b == "" || b == "0" || b == "0.00")  print "R"
    else if (b + 0 < r) print "R"
    else if (b + 0 < y) print "Y"
    else                 print "G"
  }')

  local c sym="\$"
  [[ "$currency" == "CNY" ]] && sym="¥"
  case "$color" in
    R) c="$RED" ;;
    Y) c="$YELLOW" ;;
    *) c="$GREEN" ;;
  esac

  local sep=""
  [[ -n "$label" ]] && sep="${BLUE}${label}: ${RST}"
  printf '%s%s%s%s%s' "$sep" "$c" "$sym" "$balance" "$RST"
}

fmt_vendor_plan() {
  local vendor=$1
  local pid="$ACTIVE_PID"
  if [[ -z "$pid" ]]; then
    local first_json
    first_json=$(ls "$QUOTA_CACHE_DIR/vendor-${vendor}"-[0-9a-f]*.json 2>/dev/null | head -1)
    [[ -n "$first_json" ]] && pid=$(basename "$first_json" .json | sed "s/^vendor-${vendor}-//")
  fi
  [[ -z "$pid" ]] && return
  local json="$QUOTA_CACHE_DIR/vendor-${vendor}-plan-${pid}.json"
  [[ ! -f "$json" ]] && return

  local pct
  pct=$(jq -r '.data.month_percent // 0' "$json" 2>/dev/null)
  [[ -z "$pct" || "$pct" == "null" ]] && return

  local pct_fmt
  pct_fmt=$(awk -v p="$pct" 'BEGIN { printf "%.1f", p * 100 }')

  local color
  color=$(awk -v p="$pct" '
  BEGIN {
    if (p + 0 >= 0.8) print "R"
    else if (p + 0 >= 0.5) print "Y"
    else                    print "G"
  }')

  local c
  case "$color" in
    R) c="$RED" ;;
    Y) c="$YELLOW" ;;
    *) c="$GREEN" ;;
  esac

  printf '%s%s%%%s' "$c" "$pct_fmt" "$RST"
}
fmt_glm_quota() {
  local pid="$ACTIVE_PID"
  if [[ -z "$pid" ]]; then
    local first_json
    first_json=$(ls "$QUOTA_CACHE_DIR/vendor-glm"-[0-9a-f]*.json 2>/dev/null | head -1)
    [[ -n "$first_json" ]] && pid=$(basename "$first_json" .json | sed 's/^vendor-glm-//')
  fi
  [[ -z "$pid" ]] && return
  local json="$QUOTA_CACHE_DIR/vendor-glm-${pid}.json"
  local status="$QUOTA_CACHE_DIR/vendor-glm-${pid}.status"

  if [[ -f "$status" ]]; then
    local reason
    reason=$(head -1 "$status" 2>/dev/null | cut -f2)
    printf '%sGLM: %s%s' "$RED" "${reason:-err}" "$RST"
    return
  fi

  [[ ! -f "$json" ]] && return

  local parsed
  parsed=$(jq -r '
    .data as $d
    | ($d.level // "glm") as $level
    | ($d.limits // []) as $L
    | (now * 1000) as $now_ms
    | (
        ([$L[] | select(.type=="TOKENS_LIMIT" and .unit==3 and .number==5)] | first)
        // ([$L[] | select(.type=="TOKENS_LIMIT" and (.nextResetTime // null) == null)] | first)
      ) as $h5
    | (
        ([$L[] | select(.type=="TOKENS_LIMIT" and .unit==6 and .number==1)] | first)
        // ([$L[] | select(
              .type=="TOKENS_LIMIT" and (.nextResetTime // 0) > 0
              and ((.nextResetTime - $now_ms) > (5*86400000))
              and ((.nextResetTime - $now_ms) < (9*86400000))
           )] | first)
      ) as $wk
    | [
        ($h5.percentage // ""),
        ($wk.percentage // ""),
        ($wk.nextResetTime // ""),
        $level
      ] | @tsv
  ' "$json" 2>/dev/null)

  local fivehr_pct weekly_pct weekly_reset level
  IFS=$'	' read -r fivehr_pct weekly_pct weekly_reset level <<<"$parsed"

  [[ -z "$fivehr_pct" && -z "$weekly_pct" ]] && return

  GLM_5H_PCT="$fivehr_pct"
  GLM_W_PCT="$weekly_pct"
  GLM_LEVEL="$level"

  local peak_label="GLM"
  GLM_PILL_BG=""
  local now_hm now_h_cn now_m_cn
  now_hm=$(TZ=Asia/Shanghai date +"%H %M" 2>/dev/null)
  read -r now_h_cn now_m_cn <<<"$now_hm"
  now_h_cn=$((10#${now_h_cn:-0}))
  now_m_cn=$((10#${now_m_cn:-0}))
  if (( now_h_cn >= 14 && now_h_cn < 18 )); then
    local diff_m=$(( 18*60 - now_h_cn*60 - now_m_cn ))
    local dh=$(( diff_m / 60 )) dm=$(( diff_m % 60 ))
    if (( dh > 0 )); then peak_label="🔥${dh}h${dm}m"
    else                  peak_label="🔥${dm}m"
    fi
    GLM_PILL_BG="$WT_BG_GLM_PEAK"
  fi

  local out="${BLUE}${peak_label}: ${RST}"

  if [[ -n "$fivehr_pct" ]]; then
    local p1_int p1_color cd1
    p1_int=$(awk -v p="$fivehr_pct" 'BEGIN { printf "%d", p }')
    p1_color=$(quota_pct_color "$p1_int")
    cd1=$(fmt_glm_countdown "")
    out="${out}${p1_color}${p1_int}%${RST}${BLUE} ${cd1}${RST}"
  fi

  if [[ -n "$weekly_pct" ]]; then
    local p2_int p2_color cd2
    p2_int=$(awk -v p="$weekly_pct" 'BEGIN { printf "%d", p }')
    p2_color=$(quota_pct_color "$p2_int")
    cd2=$(fmt_glm_countdown "$weekly_reset")
    [[ -n "$fivehr_pct" ]] && out="${out}${BLUE} | ${RST}"
    out="${out}${p2_color}${p2_int}%${RST}${BLUE} ${cd2}${RST}"
  fi

  GLM_PILL_OUT="$out"
}

fmt_codex_quota() {
  CODEX_WEEKLY_REMAINING_PCT=""
  CODEX_WEEKLY_USED_PCT=""
  CODEX_WEEKLY_RESET_AT=""
  CODEX_ACTIVE_ACCOUNT=""
  CODEX_5H_USED_PCT=""
  CODEX_AVAIL_SEATS=""
  CODEX_TOTAL_SEATS=""
  CODEX_FREE_AVAIL_SEATS=""
  CODEX_FREE_TOTAL_SEATS=""
  CODEX_PILL_OUT=""

  local pool_json="$QUOTA_CACHE_DIR/vendor-codex-pool.json"
  local pool_status="$QUOTA_CACHE_DIR/vendor-codex-pool.status"
  if [[ -f "$pool_json" || -f "$pool_status" ]]; then
    local status_parsed="" failed_at="" reason=""
    if [[ -f "$pool_status" ]]; then
      status_parsed=$(jq -er '
        select(type == "object")
        | .failed_at as $failed
        | .reason as $reason
        | select(($failed | type) == "number" and ($failed | isfinite) and (($failed | floor) == $failed))
        | select(($reason | type) == "string" and ($reason | test("^[a-z0-9-]+$")))
        | [$failed, $reason]
        | @tsv
      ' "$pool_status" 2>/dev/null) || {
        CODEX_PILL_OUT="${RED}GPT: invalid cache${RST}"
        printf '%s' "$CODEX_PILL_OUT"
        return
      }
      IFS=$'\t' read -r failed_at reason <<<"$status_parsed"
    fi

    if [[ ! -f "$pool_json" ]]; then
      CODEX_PILL_OUT="${RED}GPT: ${reason}${RST}"
      printf '%s' "$CODEX_PILL_OUT"
      return
    fi

    local parsed fetched_at short_label active_account u5 r5 u7 r7 avail total err_seats free_avail free_total _c_end
    parsed=$(jq -er '
      def valid_number: type == "number" and isfinite;
      def valid_pct_or_null: . == null or (valid_number and . >= 0 and . <= 100);
      def valid_ts_or_null: . == null or (valid_number and (. | floor) == . and . > 0);
      def clean_str: gsub("[\u0000-\u001f]"; "");
      select(type == "object")
      | .fetched_at as $fetched
      | .data as $d
      | select(($fetched | valid_number) and (($fetched | floor) == $fetched))
      | select(($d | type) == "object")
      | ($d.active) as $a
      | select(($a | type) == "object")
      | select(($a.short_label | type) == "string" and ($a.short_label | length) > 0)
      | select($a.used_5h_pct | valid_pct_or_null)
      | select($a.reset_5h_at | valid_ts_or_null)
      | select($a.used_7d_pct | valid_pct_or_null)
      | select($a.reset_7d_at | valid_ts_or_null)
      | select(($d.avail_seats | valid_number) and $d.avail_seats >= 0)
      | select(($d.total_seats | valid_number) and $d.total_seats > 0)
      | ($d.free_pool // {}) as $fp
      | [
          ($fetched | floor | tostring),
          ($a.short_label | clean_str),
          (($a.user // $a.short_label) | tostring | clean_str),
          (if $a.used_5h_pct == null then "" else ($a.used_5h_pct | round | tostring) end),
          (if $a.reset_5h_at == null then "" else ($a.reset_5h_at | floor | tostring) end),
          (if $a.used_7d_pct == null then "" else ($a.used_7d_pct | round | tostring) end),
          (if $a.reset_7d_at == null then "" else ($a.reset_7d_at | floor | tostring) end),
          ($d.avail_seats | floor | tostring),
          ($d.total_seats | floor | tostring),
          (($d.error_seats // 0) | floor | tostring),
          (if $fp.avail_seats == null then "" else ($fp.avail_seats | floor | tostring) end),
          (if $fp.total_seats == null then "" else ($fp.total_seats | floor | tostring) end),
          "END"
        ]
      | join("\u001f")
    ' "$pool_json" 2>/dev/null) || {
      CODEX_PILL_OUT="${RED}GPT: invalid cache${RST}"
      printf '%s' "$CODEX_PILL_OUT"
      return
    }
    IFS=$'\037' read -r fetched_at short_label active_account u5 r5 u7 r7 avail total err_seats free_avail free_total _c_end <<<"$parsed"

    if [[ -n "$failed_at" ]] && (( failed_at >= fetched_at )); then
      CODEX_PILL_OUT="${RED}GPT: ${reason}${RST}"
      printf '%s' "$CODEX_PILL_OUT"
      return
    fi

    if (( NOW_SEC_RENDER - fetched_at > 900 )); then
      CODEX_PILL_OUT="${RED}GPT: stale${RST}"
      printf '%s' "$CODEX_PILL_OUT"
      return
    fi

    CODEX_ACTIVE_ACCOUNT="$active_account"
    CODEX_5H_USED_PCT="$u5"
    CODEX_WEEKLY_USED_PCT="$u7"
    if [[ -n "$u7" ]]; then
      CODEX_WEEKLY_REMAINING_PCT=$(( 100 - u7 ))
    fi
    CODEX_WEEKLY_RESET_AT="$r7"
    CODEX_AVAIL_SEATS="$avail"
    CODEX_TOTAL_SEATS="$total"
    CODEX_FREE_AVAIL_SEATS="$free_avail"
    CODEX_FREE_TOTAL_SEATS="$free_total"

    local seat_color="$GREEN" err_tag=""
    if (( avail == 0 )); then seat_color="$RED_BOLD"
    elif (( avail * 5 <= total )); then seat_color="$YELLOW"
    fi
    if (( ${err_seats:-0} > 0 )); then
      err_tag=" ${RED}!${err_seats}${RST}"
    fi

    local body=""
    if [[ -n "$u5" ]]; then
      local c5 c7 cd5="" cd7=""
      quota_pct_color_var c5 "$u5"
      if [[ -n "$r5" ]]; then
        fmt_glm_countdown_var cd5 "$(( r5 * 1000 ))"
        body="${c5}${u5}%${RST}${BLUE} ${cd5}"
      else
        body="${c5}${u5}%${RST}${BLUE}"
      fi
      if [[ -n "$u7" ]]; then
        quota_pct_color_var c7 "$u7"
        if [[ -n "$r7" ]]; then
          fmt_glm_countdown_var cd7 "$(( r7 * 1000 ))"
          body="${body} | ${RST}${c7}${u7}%${RST}${BLUE} ${cd7} (${RST}${seat_color}${avail}/${total}${RST}${err_tag}${BLUE})${RST}"
        else
          body="${body} | ${RST}${c7}${u7}%${RST}${BLUE} (${RST}${seat_color}${avail}/${total}${RST}${err_tag}${BLUE})${RST}"
        fi
      else
        body="${body} | ${RST}${GRAY}--${RST}${BLUE} (${RST}${seat_color}${avail}/${total}${RST}${err_tag}${BLUE})${RST}"
      fi
    elif [[ -n "$u7" ]]; then
      local c7 cd7=""
      quota_pct_color_var c7 "$u7"
      if [[ -n "$r7" ]]; then
        fmt_glm_countdown_var cd7 "$(( r7 * 1000 ))"
        body="${c7}${u7}%${RST}${BLUE} ${cd7} (${RST}${seat_color}${avail}/${total}${RST}${err_tag}${BLUE})${RST}"
      else
        body="${c7}${u7}%${RST}${BLUE} (${RST}${seat_color}${avail}/${total}${RST}${err_tag}${BLUE})${RST}"
      fi
    else
      body="${GRAY}--${RST}${BLUE} (${RST}${seat_color}${avail}/${total}${RST}${err_tag}${BLUE})${RST}"
    fi
    CODEX_PILL_OUT="${BLUE}GPT: ${RST}${body}"
    printf '%s' "$CODEX_PILL_OUT"
    return
  fi

  local json="$QUOTA_CACHE_DIR/vendor-codex-local.json"
  local status="$QUOTA_CACHE_DIR/vendor-codex-local.status"
  [[ ! -f "$json" && ! -f "$status" ]] && return

  local status_parsed="" failed_at="" reason=""
  if [[ -f "$status" ]]; then
    status_parsed=$(jq -er '
      select(type == "object")
      | .failed_at as $failed
      | .reason as $reason
      | select(($failed | type) == "number" and ($failed | isfinite) and (($failed | floor) == $failed))
      | select(($reason | type) == "string" and ($reason | test("^[a-z0-9-]+$")))
      | [$failed, $reason]
      | @tsv
    ' "$status" 2>/dev/null) || {
      CODEX_PILL_OUT="${RED}GPT: invalid cache${RST}"
      printf '%s' "$CODEX_PILL_OUT"
      return
    }
    IFS=$'\t' read -r failed_at reason <<<"$status_parsed"
  fi

  if [[ ! -f "$json" ]]; then
    CODEX_PILL_OUT="${RED}GPT: ${reason}${RST}"
    printf '%s' "$CODEX_PILL_OUT"
    return
  fi

  local parsed fetched_at weekly_state used_pct remaining_pct reset_at
  parsed=$(jq -er '
    def valid_number: type == "number" and isfinite;
    def valid_percent: valid_number and . >= 0 and . <= 100;
    select(type == "object")
    | .fetched_at as $fetched
    | .data as $data
    | select(($fetched | valid_number) and (($fetched | floor) == $fetched))
    | select(($data | type) == "object")
    | ($data | if has("weekly") then .weekly else null end) as $weekly
    | if $weekly == null then
        [$fetched, "none", "", "", ""]
      else
        select(($weekly | type) == "object")
        | $weekly.used_percent as $used
        | select($used | valid_percent)
        | (if ($weekly | has("remaining_percent")) then $weekly.remaining_percent else 100 - $used end) as $remaining
        | select($remaining | valid_percent)
        | select((((($used + $remaining) - 100) | fabs) <= 0.000001))
        | (if ($weekly | has("reset_at")) then $weekly.reset_at else null end) as $reset
        | select($reset == null or (($reset | valid_number) and (($reset | floor) == $reset) and $reset > 0))
        | [$fetched, "weekly", $used, $remaining, (if $reset == null then "" else $reset end)]
      end
    | @tsv
  ' "$json" 2>/dev/null) || {
    CODEX_PILL_OUT="${RED}GPT: invalid cache${RST}"
    printf '%s' "$CODEX_PILL_OUT"
    return
  }
  IFS=$'\t' read -r fetched_at weekly_state used_pct remaining_pct reset_at <<<"$parsed"

  if [[ -n "$failed_at" ]] && (( failed_at >= fetched_at )); then
    CODEX_PILL_OUT="${RED}GPT: ${reason}${RST}"
    printf '%s' "$CODEX_PILL_OUT"
    return
  fi

  [[ "$weekly_state" == "none" ]] && return

  local now_sec
  now_sec=$NOW_SEC_RENDER
  if (( now_sec - fetched_at > 90 )); then
    CODEX_PILL_OUT="${RED}GPT: stale${RST}"
    printf '%s' "$CODEX_PILL_OUT"
    return
  fi

  CODEX_WEEKLY_REMAINING_PCT="$remaining_pct"
  CODEX_WEEKLY_USED_PCT="$used_pct"
  CODEX_WEEKLY_RESET_AT="$reset_at"

  local color
  quota_pct_color_var color "$used_pct"
  if [[ -n "$reset_at" ]]; then
    local countdown reset_ms
    reset_ms=$(( reset_at * 1000 ))
    fmt_glm_countdown_var countdown "$reset_ms"
    CODEX_PILL_OUT="${BLUE}GPT: ${RST}${color}${used_pct}%${RST}${BLUE} ${countdown}${RST}"
  else
    CODEX_PILL_OUT="${BLUE}GPT: ${RST}${color}${used_pct}%${RST}"
  fi
  printf '%s' "$CODEX_PILL_OUT"
}

# Producer is cliproxyapi-setup's grok-quota LaunchAgent (5-min samples of Grok Build's
# _x.ai/billing). Polling billing here would spawn a grok agent process on every render.
fmt_grok_quota() {
  GROK_WEEKLY_USED_PCT=""
  GROK_WEEKLY_RESET_AT=""
  GROK_PILL_OUT=""

  local samples="${GROK_QUOTA_SAMPLES:-$HOME/.cli-proxy-api/grok-quota-samples.jsonl}"
  [[ -f "$samples" ]] || return

  local parsed sampled_at used_pct reset_at
  parsed=$(tail -n 1 "$samples" | jq -er '
    def utc_epoch: sub("\\.[0-9]+"; "") | sub("(\\+00:00|Z)$"; "Z") | fromdateiso8601;
    select(type == "object")
    | select((.pct | type) == "number" and .pct >= 0 and .pct <= 100)
    | select((.at | type) == "string" and (.period_start | type) == "string")
    | [(.at | utc_epoch), (.pct | floor), ((.period_start | utc_epoch) + 604800)]
    | @tsv
  ' 2>/dev/null) || {
    GROK_PILL_OUT="${RED}Grok: invalid cache${RST}"
    printf '%s' "$GROK_PILL_OUT"
    return
  }
  IFS=$'\t' read -r sampled_at used_pct reset_at <<<"$parsed"

  # three missed 5-min samples: the agent is down or the grok login expired
  if (( NOW_SEC_RENDER - sampled_at > 900 )); then
    GROK_PILL_OUT="${RED}Grok: stale${RST}"
    printf '%s' "$GROK_PILL_OUT"
    return
  fi

  GROK_WEEKLY_USED_PCT="$used_pct"
  GROK_WEEKLY_RESET_AT="$reset_at"

  local color countdown
  quota_pct_color_var color "$used_pct"
  fmt_glm_countdown_var countdown "$(( reset_at * 1000 ))"
  GROK_PILL_OUT="${BLUE}Grok: ${RST}${color}${used_pct}%${RST}${BLUE} ${countdown}${RST}"
  printf '%s' "$GROK_PILL_OUT"
}

# Grok Bot is a separate weekly pool; producer is grok-bot-usage.mjs on the daemon's 5-min cycle.
fmt_grok_bot_quota() {
  GROK_BOT_USED_PCT=""
  GROK_BOT_RESET_AT=""
  GROK_BOT_OUT=""

  local json="$QUOTA_CACHE_DIR/vendor-grok-bot-local.json"
  local status="$QUOTA_CACHE_DIR/vendor-grok-bot-local.status"
  [[ ! -f "$json" && ! -f "$status" ]] && return

  local fetched_at="" used_pct="" reset_at=""
  if [[ -f "$json" ]]; then
    local parsed
    parsed=$(jq -er '
      select(type == "object")
      | select((.fetched_at | type) == "number")
      | select((.data.used_percent | type) == "number" and .data.used_percent >= 0)
      | select((.data.reset_at | type) == "number" and .data.reset_at > 0)
      | [(.fetched_at | floor), (.data.used_percent | round), (.data.reset_at | floor)]
      | @tsv
    ' "$json" 2>/dev/null) || {
      GROK_BOT_OUT="${RED}Bot: invalid cache${RST}"
      printf '%s' "$GROK_BOT_OUT"
      return
    }
    IFS=$'\t' read -r fetched_at used_pct reset_at <<<"$parsed"
  fi

  if [[ -f "$status" ]]; then
    local failed_at reason
    IFS=$'\t' read -r failed_at reason <<<"$(jq -er '
      select((.failed_at | type) == "number" and (.reason | type) == "string" and (.reason | test("^[a-z0-9-]+$")))
      | [(.failed_at | floor), .reason] | @tsv
    ' "$status" 2>/dev/null)"
    if [[ -n "${failed_at:-}" ]] && (( failed_at >= ${fetched_at:-0} )); then
      GROK_BOT_OUT="${RED}Bot: ${reason}${RST}"
      printf '%s' "$GROK_BOT_OUT"
      return
    fi
  fi
  [[ -z "$fetched_at" ]] && return

  if (( NOW_SEC_RENDER - fetched_at > 900 )); then
    GROK_BOT_OUT="${RED}Bot: stale${RST}"
    printf '%s' "$GROK_BOT_OUT"
    return
  fi

  GROK_BOT_USED_PCT="$used_pct"
  GROK_BOT_RESET_AT="$reset_at"

  local color countdown
  quota_pct_color_var color "$used_pct"
  fmt_glm_countdown_var countdown "$(( reset_at * 1000 ))"
  GROK_BOT_OUT="${BLUE}Bot: ${RST}${color}${used_pct}%${RST}${BLUE} ${countdown}${RST}"
  printf '%s' "$GROK_BOT_OUT"
}

# Devin pool aggregate health; producer is devin-pool-usage.mjs on the daemon's 60s cycle.
fmt_devin_pool_quota() {
  DEVIN_1D_USED_PCT=""
  DEVIN_7D_USED_PCT=""
  DEVIN_AVAIL_SEATS=""
  DEVIN_TOTAL_SEATS=""
  DEVIN_BALANCE_USD=""
  DEVIN_PILL_OUT=""

  local json="$QUOTA_CACHE_DIR/vendor-devin-pool.json"
  local status="$QUOTA_CACHE_DIR/vendor-devin-pool.status"
  [[ ! -f "$json" && ! -f "$status" ]] && return

  local fetched_at="" mode="" u1="" r1="" u7="" r7="" avail="" total="" err_seats="" bal="" _d_end=""
  if [[ -f "$json" ]]; then
    local parsed
    parsed=$(jq -er '
      def valid_number: type == "number" and isfinite;
      def valid_pct_or_null: . == null or (valid_number and . >= 0 and . <= 100);
      def valid_ts_or_null: . == null or (valid_number and . > 0);
      select(type == "object")
      | select((.fetched_at | valid_number))
      | .data as $d
      | select(($d | type) == "object")
      | select($d.used_1d_pct | valid_pct_or_null)
      | select($d.reset_1d_at | valid_ts_or_null)
      | select($d.used_7d_pct | valid_pct_or_null)
      | select($d.reset_7d_at | valid_ts_or_null)
      | select(($d.avail_seats | valid_number) and $d.avail_seats >= 0)
      | select(($d.total_seats | valid_number) and $d.total_seats > 0)
      | ($d.tiers // null) as $t
      | (if ($t | type) == "object" then
           if ($t.teams != null and $t.max != null) then "mixed"
           elif ($t.teams != null) then "teams"
           elif ($t.max != null) then "max"
           else "teams" end
         elif $d.used_1d_pct == null and $d.used_7d_pct != null then "max"
         else "teams" end) as $mode
      | (if $mode == "mixed" or $mode == "teams" then
           (if ($t | type) == "object" and ($t.teams | type) == "object" then $t.teams.used_1d_pct else $d.used_1d_pct end)
         else null end) as $u1
      | (if $mode == "mixed" or $mode == "teams" then
           (if ($t | type) == "object" and ($t.teams | type) == "object" then $t.teams.reset_1d_at else $d.reset_1d_at end)
         else null end) as $r1
      | (if $mode == "mixed" then
           $d.used_7d_pct
         elif $mode == "max" then
           (if ($t | type) == "object" and ($t.max | type) == "object" then $t.max.used_7d_pct else $d.used_7d_pct end)
         elif ($t | type) == "object" and ($t.teams | type) == "object" then $t.teams.used_7d_pct
         else $d.used_7d_pct end) as $u7
      | (if $mode == "mixed" then
           $d.reset_7d_at
         elif $mode == "max" then
           (if ($t | type) == "object" and ($t.max | type) == "object" then $t.max.reset_7d_at else $d.reset_7d_at end)
         elif ($t | type) == "object" and ($t.teams | type) == "object" then $t.teams.reset_7d_at
         else $d.reset_7d_at end) as $r7
      | select($u1 | valid_pct_or_null)
      | select($r1 | valid_ts_or_null)
      | select($u7 | valid_pct_or_null)
      | select($r7 | valid_ts_or_null)
      | select($u1 != null or $u7 != null)
      | [
          (.fetched_at | floor | tostring),
          $mode,
          (if $u1 == null then "" else ($u1 | round | tostring) end),
          (if $r1 == null then "" else ($r1 | floor | tostring) end),
          (if $u7 == null then "" else ($u7 | round | tostring) end),
          (if $r7 == null then "" else ($r7 | floor | tostring) end),
          ($d.avail_seats | floor | tostring),
          ($d.total_seats | floor | tostring),
          (($d.error_seats // 0) | floor | tostring),
          (($d.balance_usd // "") | tostring | gsub("[\u0000-\u001f\u007f]"; "")),
          "END"
        ]
      | join("\u001f")
    ' "$json" 2>/dev/null) || {
      DEVIN_PILL_OUT="${RED}Devin: invalid cache${RST}"
      printf '%s' "$DEVIN_PILL_OUT"
      return
    }
    IFS=$'\037' read -r fetched_at mode u1 r1 u7 r7 avail total err_seats bal _d_end <<<"$parsed"
  fi

  if [[ -f "$status" ]]; then
    local failed_at reason
    IFS=$'\t' read -r failed_at reason <<<"$(jq -er '
      select((.failed_at | type) == "number" and (.reason | type) == "string" and (.reason | test("^[a-z0-9-]+$")))
      | [(.failed_at | floor), .reason] | @tsv
    ' "$status" 2>/dev/null)"
    if [[ -n "${failed_at:-}" ]] && (( failed_at >= ${fetched_at:-0} )); then
      DEVIN_PILL_OUT="${RED}Devin: ${reason}${RST}"
      printf '%s' "$DEVIN_PILL_OUT"
      return
    fi
  fi
  [[ -z "$fetched_at" ]] && return

  if (( NOW_SEC_RENDER - fetched_at > 900 )); then
    DEVIN_PILL_OUT="${RED}Devin: stale${RST}"
    printf '%s' "$DEVIN_PILL_OUT"
    return
  fi

  DEVIN_1D_USED_PCT="$u1"
  DEVIN_7D_USED_PCT="$u7"
  DEVIN_AVAIL_SEATS="$avail"
  DEVIN_TOTAL_SEATS="$total"
  DEVIN_BALANCE_USD="$bal"

  local c1="" c7="" cd1="" cd7="" part1="" part2="" seat_color="$GREEN" err_tag=""
  if (( avail == 0 )); then seat_color="$RED_BOLD"
  elif (( (avail <= 1 && total > 1) || avail * 5 <= total )); then seat_color="$YELLOW"
  fi
  if (( ${err_seats:-0} > 0 )); then
    err_tag=" ${RED}!${err_seats}${RST}"
  fi

  local seat_part="(${RST}${seat_color}${avail}/${total}${RST}${err_tag}${BLUE})"
  if [[ "$mode" == "mixed" || "$mode" == "max" ]]; then
    if [[ -n "$u7" ]]; then
      quota_pct_color_var c7 "$u7"
      if [[ -n "$r7" ]]; then
        fmt_glm_countdown_var cd7 "$(( r7 * 1000 ))"
        part2="${c7}${u7}%${RST}${BLUE} ${cd7}"
      else
        part2="${c7}${u7}%${RST}${BLUE}"
      fi
    else
      part2="${GRAY}?${RST}${BLUE}"
    fi
    DEVIN_PILL_OUT="${BLUE}Devin: ${RST}${part2} ${seat_part}${RST}"
  else
    if [[ -n "$u1" ]]; then
      quota_pct_color_var c1 "$u1"
      if [[ -n "$r1" ]]; then
        fmt_glm_countdown_var cd1 "$(( r1 * 1000 ))"
        part1="${c1}${u1}%${RST}${BLUE} ${cd1}"
      else
        part1="${c1}${u1}%${RST}${BLUE}"
      fi
    else
      part1="${GRAY}?${RST}${BLUE}"
    fi
    if [[ -n "$u7" ]]; then
      quota_pct_color_var c7 "$u7"
      if [[ -n "$r7" ]]; then
        fmt_glm_countdown_var cd7 "$(( r7 * 1000 ))"
        part2="${c7}${u7}%${RST}${BLUE} ${cd7}"
      else
        part2="${c7}${u7}%${RST}${BLUE}"
      fi
    else
      part2="${GRAY}?${RST}${BLUE}"
    fi
    DEVIN_PILL_OUT="${BLUE}Devin: ${RST}${part1} | ${RST}${part2} ${seat_part}${RST}"
  fi
  printf '%s' "$DEVIN_PILL_OUT"
}

usage_part=""
if [[ -x "$HOME/.claude/scripts/usage-color.sh" ]]; then
  usage_memo="$CACHE_DIR/usage-pill-${safe_session_id:-none}.memo"
  shopt -s nullglob
  _u_files=("$QUOTA_CACHE_DIR"/quota-*.json "$QUOTA_CACHE_DIR"/quota-*.status)
  shopt -u nullglob
  u_stat="empty"
  (( ${#_u_files[@]} > 0 )) && stat_memo_key u_stat "${_u_files[@]}"
  : "${u_stat:=empty}"
  u_cached=0
  if [[ -f "$usage_memo" ]]; then
    u_memo_ts=0 ; u_memo_stat=""
    { read -r u_memo_ts u_memo_stat; read -r usage_part; } < "$usage_memo" 2>/dev/null || true
    [[ "${u_memo_ts:-}" =~ ^[0-9]+$ ]] || u_memo_ts=0
    if (( NOW_SEC_RENDER >= u_memo_ts && NOW_SEC_RENDER - u_memo_ts < 5 )) && [[ "$u_memo_stat" == "$u_stat" ]]; then
      u_cached=1
    else
      usage_part=""
    fi
  fi
  if (( ! u_cached )); then
    usage_part=$(CC_SESSION_ID="$safe_session_id" "$HOME/.claude/scripts/usage-color.sh" 2>/dev/null || echo "")
    if [[ -d "$CACHE_DIR" ]]; then
      memo_tmp=$(mktemp "$CACHE_DIR/.usage-pill.XXXXXX" 2>/dev/null) &&
        printf '%s %s\n%s\n' "$NOW_SEC_RENDER" "$u_stat" "$usage_part" > "$memo_tmp" &&
        mv "$memo_tmp" "$usage_memo"
    fi
  fi
fi
trim_ws() {
  local s="$1"
  s="${s#"${s%%[! ]*}"}"
  s="${s%"${s##*[! ]}"}"
  printf '%s' "$s"
}
if [[ -n "$usage_part" ]]; then
  # usage-color.sh joins accounts with "||" — split into one pill per account
  usage_rest="$usage_part"
  usage_i=0
  while :; do
    if [[ "$usage_rest" == *"||"* ]]; then
      usage_chunk="${usage_rest%%||*}"
      usage_rest="${usage_rest#*||}"
    else
      usage_chunk="$usage_rest"
      usage_rest=""
    fi
    usage_chunk="${usage_chunk#"${usage_chunk%%[! ]*}"}"
    usage_chunk="${usage_chunk%"${usage_chunk##*[! ]}"}"
    if [[ -n "$usage_chunk" ]]; then
      if (( usage_i % 2 == 0 )); then
        push_seg 2 "$WT_BG_USAGE" "$usage_chunk"
      else
        push_seg 2 "$WT_BG_USAGE2" "$usage_chunk"
      fi
      usage_i=$((usage_i+1))
    fi
    [[ -z "$usage_rest" ]] && break
  done
fi

vendor_memo="$CACHE_DIR/vendor-pills.memo"
_v_samples="${GROK_QUOTA_SAMPLES:-$HOME/.cli-proxy-api/grok-quota-samples.jsonl}"
stat_memo_key v_stat \
  "$QUOTA_CACHE_DIR/vendor-codex-pool.json" \
  "$QUOTA_CACHE_DIR/vendor-codex-pool.status" \
  "$QUOTA_CACHE_DIR/vendor-codex-local.json" \
  "$QUOTA_CACHE_DIR/vendor-codex-local.status" \
  "$_v_samples" \
  "$QUOTA_CACHE_DIR/vendor-grok-bot-local.json" \
  "$QUOTA_CACHE_DIR/vendor-grok-bot-local.status" \
  "$QUOTA_CACHE_DIR/vendor-devin-pool.json" \
  "$QUOTA_CACHE_DIR/vendor-devin-pool.status"
: "${v_stat:=empty}"
v_cached=0
if [[ -f "$vendor_memo" ]]; then
  v_memo_ts=0 ; v_memo_stat="" ; _v_end=""
  {
    read -r v_memo_ts v_memo_stat
    IFS=$'\037' read -r CODEX_PILL_OUT CODEX_WEEKLY_REMAINING_PCT CODEX_WEEKLY_USED_PCT CODEX_WEEKLY_RESET_AT \
      CODEX_ACTIVE_ACCOUNT CODEX_5H_USED_PCT CODEX_AVAIL_SEATS CODEX_TOTAL_SEATS CODEX_FREE_AVAIL_SEATS CODEX_FREE_TOTAL_SEATS \
      GROK_PILL_OUT GROK_WEEKLY_USED_PCT GROK_WEEKLY_RESET_AT \
      GROK_BOT_OUT GROK_BOT_USED_PCT GROK_BOT_RESET_AT \
      DEVIN_PILL_OUT DEVIN_1D_USED_PCT DEVIN_7D_USED_PCT DEVIN_AVAIL_SEATS DEVIN_TOTAL_SEATS DEVIN_BALANCE_USD _v_end
  } < "$vendor_memo" 2>/dev/null || true
  [[ "${v_memo_ts:-}" =~ ^[0-9]+$ ]] || v_memo_ts=0
  if (( NOW_SEC_RENDER >= v_memo_ts && NOW_SEC_RENDER - v_memo_ts < 5 )) && [[ "$v_memo_stat" == "$v_stat" && "${_v_end:-}" == "END" ]]; then
    v_cached=1
  else
    CODEX_PILL_OUT="" ; CODEX_WEEKLY_REMAINING_PCT="" ; CODEX_WEEKLY_USED_PCT="" ; CODEX_WEEKLY_RESET_AT=""
    CODEX_ACTIVE_ACCOUNT="" ; CODEX_5H_USED_PCT="" ; CODEX_AVAIL_SEATS="" ; CODEX_TOTAL_SEATS="" ; CODEX_FREE_AVAIL_SEATS="" ; CODEX_FREE_TOTAL_SEATS=""
    GROK_PILL_OUT="" ; GROK_WEEKLY_USED_PCT="" ; GROK_WEEKLY_RESET_AT=""
    GROK_BOT_OUT="" ; GROK_BOT_USED_PCT="" ; GROK_BOT_RESET_AT=""
    DEVIN_PILL_OUT="" ; DEVIN_1D_USED_PCT="" ; DEVIN_7D_USED_PCT="" ; DEVIN_AVAIL_SEATS="" ; DEVIN_TOTAL_SEATS="" ; DEVIN_BALANCE_USD=""
  fi
fi
if (( ! v_cached )); then
  fmt_codex_quota >/dev/null 2>&1 || true
  fmt_grok_quota >/dev/null 2>&1 || true
  fmt_grok_bot_quota >/dev/null 2>&1 || true
  fmt_devin_pool_quota >/dev/null 2>&1 || true
  if [[ -d "$CACHE_DIR" ]]; then
    memo_tmp=$(mktemp "$CACHE_DIR/.vendor-pills.XXXXXX" 2>/dev/null) &&
      printf '%s %s\n%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037END\n' \
        "$NOW_SEC_RENDER" "$v_stat" \
        "$CODEX_PILL_OUT" "$CODEX_WEEKLY_REMAINING_PCT" "$CODEX_WEEKLY_USED_PCT" "$CODEX_WEEKLY_RESET_AT" \
        "$CODEX_ACTIVE_ACCOUNT" "$CODEX_5H_USED_PCT" "$CODEX_AVAIL_SEATS" "$CODEX_TOTAL_SEATS" "$CODEX_FREE_AVAIL_SEATS" "$CODEX_FREE_TOTAL_SEATS" \
        "$GROK_PILL_OUT" "$GROK_WEEKLY_USED_PCT" "$GROK_WEEKLY_RESET_AT" \
        "$GROK_BOT_OUT" "$GROK_BOT_USED_PCT" "$GROK_BOT_RESET_AT" \
        "$DEVIN_PILL_OUT" "$DEVIN_1D_USED_PCT" "$DEVIN_7D_USED_PCT" "$DEVIN_AVAIL_SEATS" "$DEVIN_TOTAL_SEATS" "$DEVIN_BALANCE_USD" > "$memo_tmp" &&
      mv "$memo_tmp" "$vendor_memo"
  fi
fi
[[ -n "$CODEX_PILL_OUT" ]] && push_seg 2 "$WT_BG_CODEX" "$CODEX_PILL_OUT"

grok_seg="$GROK_PILL_OUT"
if [[ -n "$GROK_BOT_OUT" ]]; then
  if [[ -n "$grok_seg" ]]; then grok_seg="${grok_seg}${BLUE} | ${RST}${GROK_BOT_OUT}"
  else grok_seg="${BLUE}Grok ${RST}${GROK_BOT_OUT}"
  fi
fi
[[ -n "$grok_seg" ]] && push_seg 2 "$WT_BG_GROK" "$grok_seg"
[[ -n "$DEVIN_PILL_OUT" ]] && push_seg 2 "$WT_BG_DEVIN" "$DEVIN_PILL_OUT"

# ----- Line 3 -----
# context-bar
printf -v ctx_used_int '%.0f' "${ctx_used_pct:-0}" 2>/dev/null || ctx_used_int=0
[[ "$ctx_used_int" =~ ^-?[0-9]+$ ]] || ctx_used_int=0
[[ "$ctx_size" =~ ^[0-9]+$ ]] || ctx_size=0
[[ "$ctx_used_tokens" =~ ^[0-9]+$ ]] || ctx_used_tokens=0
if (( ctx_size > 0 )); then
  ctx_used_k=$(( ctx_used_tokens / 1000 ))
  ctx_total_k=$(( ctx_size / 1000 ))
else
  ctx_used_k=0
  ctx_total_k=0
fi

bar_width=$WT_BAR_WIDTH
bar_filled=$(( (ctx_used_int * bar_width + 50) / 100 ))
(( bar_filled > bar_width )) && bar_filled=$bar_width
(( bar_filled < 0 )) && bar_filled=0
bar=""
i=0
while (( i < bar_width )); do
  if (( i < bar_filled )); then bar="${bar}${WT_BAR_FILL}"
  else bar="${bar}${WT_BAR_EMPTY}"
  fi
  i=$(( i + 1 ))
done
ctx_bar_fmt="⛁ [${bar}] ${ctx_used_k}k/${ctx_total_k}k (${ctx_used_int}%)"
if   (( ctx_used_int >= 75 )); then _ctx_pc="$VL_FG_HOT"
elif (( ctx_used_int >= 50 )); then _ctx_pc="$VL_FG_WARN"
else                                _ctx_pc="$VL_FG_OK"; fi
fg_var _fg_ctx "$_ctx_pc"
fg_var _fg_dim "$VL_FG_DIM"
ctx_seg="${_fg_ctx}⛁ ${bar} ${ctx_used_int}%${RST}${_fg_dim} ${ctx_used_k}k/${ctx_total_k}k${RST}"

# read daemon-written widgets
read_widget cpu cpu.txt 'CPU: ?'
read_widget thermals thermals.txt '🌡️ ?'
read_widget free_mem memory.txt 'Mem: ?'
read_widget disk disk.txt '💾 ?'
read_widget battery battery.txt '🔋?'

push_seg 3 "$WT_BG_CTX"  "$ctx_seg"
push_seg 3 "$WT_BG_SYS"  "$cpu"
push_seg 3 "$WT_BG_SYS2" "$thermals"
push_seg 3 "$WT_BG_SYS"  "$free_mem"
push_seg 3 "$WT_BG_SYS2" "$disk"
push_seg 3 "$WT_BG_SYS"  "$battery"

# ----- Render segments and fit to terminal width -----
render_line_var line1 1
render_line_var line2 2
render_line_var line3 3
line1_full="$line1"
line2_full="$line2"
line3_full="$line3"

herdr_app_dir="${HERDR_APP_HOME:-$HOME/.config/herdr-app}"
herdr_app_sock="${HERDR_APP_SOCK:-$herdr_app_dir/herdr-app.sock}"
herdr_hc_local=0
if [[ -n "${HC_TERMINAL_ID:-}" && "$HC_TERMINAL_ID" =~ ^[A-Za-z0-9_/-]+$ && -n "${HC_TERMINAL_SOCKET:-}" && "$HC_TERMINAL_SOCKET" == "$HOME/"* && -S "$HC_TERMINAL_SOCKET" ]]; then
  herdr_hc_local=1
fi
herdr_mod_active=0
if [[ -z "${WT_NO_LOG:-}" && -z "${WT_FORCE_STDOUT:-}" && -n "${HC_TERMINAL_ID:-}" && "$HC_TERMINAL_ID" =~ ^[A-Za-z0-9_/-]+$ && ( -S "$herdr_app_sock" || "$herdr_hc_local" == "1" ) ]]; then
  herdr_mod_active=1
fi

if (( ! herdr_mod_active )); then
  if [[ -n "${WT_FORCE_COLS:-}" ]]; then cols="$WT_FORCE_COLS"
  elif [[ "${COLUMNS:-}" =~ ^[0-9]+$ ]] && (( COLUMNS > 0 )); then cols="$COLUMNS"
  else cols=$(probe_cols); fi
  effective_cols=20
  if [[ -n "$cols" && "$cols" -gt 0 ]]; then
    effective_cols=$(( cols - 6 ))
    (( effective_cols < 20 )) && effective_cols=20
  fi

  if [[ "$WT_LAYOUT" == "auto" ]]; then
    # merge all segments into one stream, greedy-wrap by visible width
    RB=( ${S1_BG[@]+"${S1_BG[@]}"} ${S2_BG[@]+"${S2_BG[@]}"} ${S3_BG[@]+"${S3_BG[@]}"} )
    RT=( ${S1_TX[@]+"${S1_TX[@]}"} ${S2_TX[@]+"${S2_TX[@]}"} ${S3_TX[@]+"${S3_TX[@]}"} )
    total=${#RB[@]}
    if (( total > 0 )); then
      SEG_W=()
      while IFS= read -r w; do
        SEG_W[${#SEG_W[@]}]=$w
      done < <(for t in "${RT[@]}"; do printf '%s\0' "$t"; done | seg_widths)
      if [[ "$WT_STYLE" == "lean" ]]; then cap_w=0; sep_w=2; pad_w=0
      else                                 cap_w=2; sep_w=1; pad_w=2; fi
      start=0 ; nlines=1 ; cur=$(( cap_w + SEG_W[0] + pad_w ))
      out_rows=""
      _row_str=""
      for ((i=1; i<total; i++)); do
        need=$(( cur + sep_w + SEG_W[i] + pad_w ))
        if (( need > effective_cols && nlines < WT_MAX_LINES )); then
          render_range_var _row_str "$start" $((i-1))
          out_rows="${out_rows}${_row_str}"$'\n'
          start=$i ; nlines=$((nlines+1)) ; cur=$(( cap_w + SEG_W[i] + pad_w ))
        else
          cur=$need
        fi
      done
      render_range_var _row_str "$start" $((total-1))
      out_rows="${out_rows}${_row_str}"
      printf '%s\n' "$out_rows"
    fi
  else
    if [[ -n "$line2" ]]; then
      fit_and_print_lines "$effective_cols" "$line1" "$line2" "$line3"
    else
      fit_and_print_lines "$effective_cols" "$line1" "$line3"
    fi
  fi
fi

# preview mode: skip side effects (herdr mod bridge + i18n bridge + widget-log)
[[ -n "${WT_NO_LOG:-}" ]] && exit 0

# ----- herdr-restore replay snapshot: fire and forget, so statusline latency and output never depend on it -----
if (( herdr_mod_active )) && [[ -n "$session_id" ]]; then
  _hr_bin="${HERDR_RESTORE_BIN:-herdr-restore}"
  # Recording on every refresh cost about 0.4 of a CPU core with 30 sessions (2026-11-24: 6.6 records/s,
  # ~67 ms each), so record once a minute unless the session or effort changed. Builtins only: no forks.
  _hr_stamp="$CACHE_DIR/herdr-restore-${HC_TERMINAL_ID//\//_}.stamp"
  _hr_last=0 ; _hr_sid="" ; _hr_eff=""
  # `2>/dev/null` goes before the file redirection: bash applies them left to right, so a stamp that cannot
  # be opened would otherwise print its error into the statusline's stderr.
  [[ -f "$_hr_stamp" ]] && read -r _hr_last _hr_sid _hr_eff 2>/dev/null < "$_hr_stamp"
  # 10#: a stamp time with a leading zero is an octal error in (( )) otherwise.
  [[ "$_hr_last" =~ ^[0-9]+$ ]] && _hr_last=$(( 10#$_hr_last )) || _hr_last=0
  # A stamp time ahead of now means the clock moved back; waiting out "a minute" from it could take hours.
  if [[ "$_hr_sid" != "$session_id" || "$_hr_eff" != "$effort_level" ]] \
      || (( _hr_last > NOW_SEC_RENDER || NOW_SEC_RENDER - _hr_last >= 60 )); then
    if command -v "$_hr_bin" >/dev/null 2>&1; then
      printf '%s %s %s\n' "$NOW_SEC_RENDER" "$session_id" "$effort_level" 2>/dev/null > "$_hr_stamp"
      ( "$_hr_bin" record --terminal="$HC_TERMINAL_ID" --session="$session_id" --cwd="$cwd" \
          --effort="$effort_level" --transcript="$transcript_path" --from-pid="$PPID" \
          </dev/null >/dev/null 2>&1 & )
    fi
  fi
fi

# ----- Herdr.app workspace-status mod bridge -----
if [[ -d "$herdr_app_dir" || "$herdr_hc_local" == "1" ]]; then
  herdr_status_dir="$herdr_app_dir/data/cc-status"
  mkdir -p "$herdr_status_dir" "$herdr_app_dir/data/cc-controls" 2>/dev/null
  claude_sub=1
  if [[ -n "${CC_VENDOR:-}" || -n "${ANTHROPIC_API_KEY:-}" || -n "${ANTHROPIC_AUTH_TOKEN:-}" ]]; then
    claude_sub=0
  elif [[ -n "${ANTHROPIC_BASE_URL:-}" && "$ANTHROPIC_BASE_URL" != "https://api.anthropic.com"* && "$ANTHROPIC_BASE_URL" != "http://localhost:8080"* && "$ANTHROPIC_BASE_URL" != "http://127.0.0.1:8318"* ]]; then
    claude_sub=0
  else
    case "${model_id:-$model_name}" in
      claude-*|Opus*|Fable*|Sonnet*|Haiku*|opus*|fable*|sonnet*|haiku*) ;;
      *) claude_sub=0 ;;
    esac
  fi
  auto_mode=false
  router_mode=""
  router_static=false
  if [[ "${PERSONAL_BOT_SESSION:-0}" == "1" || "${CCROUTE_STATIC_ROUTER:-0}" == "1" ]]; then
    router_static=true
  fi
  if [[ "${HERDR_GLOBAL_ONLY:-0}" != "1" && "${HC_TERMINAL_ID:-}" =~ ^[A-Za-z0-9_/-]{1,72}$ ]]; then
    auto_mode=$(python3 -IB "$SCRIPT_DIR/../auto-mode/mode.py" status 2>/dev/null |
      jq -r '.enabled == true' 2>/dev/null) || auto_mode=false
    if [[ "$router_static" != "true" ]]; then
      router_mode=$(python3 -IB "$SCRIPT_DIR/../ccroute/mode.py" status 2>/dev/null |
        jq -r '.mode // empty' 2>/dev/null) || router_mode=""
    fi
  fi
  # Only the per-terminal Herdr payload consumes transcript skills; match Perl's `$` trailing-LF semantics.
  skills_json="[]"
  _hc_tid="${HC_TERMINAL_ID:-}"
  if [[ -n "$safe_session_id" && "${HERDR_GLOBAL_ONLY:-0}" != "1" && "${_hc_tid%$'\n'}" =~ ^[A-Za-z0-9_/-]+$ ]]; then
    skills_memo="$CACHE_DIR/skills-widget-${safe_session_id}.memo"
    tp_skills="[]"
    skills_cached=0
    if [[ -n "$transcript_path" && -f "$transcript_path" ]]; then
      sk_m_mtime="" ; sk_m_size="" ; sk_m_json=""
      if [[ -n "${t_stat:-}" && -f "$skills_memo" ]]; then
        { read -r sk_m_mtime sk_m_size; read -r sk_m_json; } < "$skills_memo" 2>/dev/null || true
        if [[ "$sk_m_mtime $sk_m_size" == "$t_stat" && -n "$sk_m_json" ]]; then
          tp_skills="$sk_m_json"
          skills_cached=1
        fi
      fi
      if (( ! skills_cached )); then
        tp_skills=$(jq -Rcnr '
          def is_builtin: test("^(clear|compact|reload-plugins|help|exit|quit|model|effort|fast|config|status|permissions|hooks|mcp|plugin|login|logout|doctor|memory|cost|resume|rename|color|vim|theme)$");
          [inputs | fromjson? | select(.timestamp) |
            .timestamp as $stamp |
            # Preserve the original scan failure on a non-string timestamp.
            if ($stamp | type) != "string" then error("invalid skill timestamp") else . end |
            (.uuid // $stamp) as $ev_id |
            (if .type == "assistant" and (.message.content | type) == "array" then
              (.message.content[] | select(.type == "tool_use" and .name == "Skill" and (.input.skill | type) == "string") | {key: (.id // $ev_id), name: .input.skill})
            elif .type == "user" and (.message.content | type) == "string" then
              (.message.content | capture("<command-name>/(?<cmd>[a-zA-Z0-9_:-]+)</command-name>")? | select(.cmd != null) | {key: $ev_id, name: .cmd})
            else empty end)
            | select((.name | is_builtin) | not)
            | .ts = ($stamp | sub("\\.[0-9]+Z$"; "Z") | fromdateiso8601? // 0)
          ] | unique_by(.key)' "$transcript_path" 2>/dev/null || echo "[]")
        if [[ -n "${t_stat:-}" && -d "$CACHE_DIR" ]]; then
          memo_tmp=$(mktemp "$CACHE_DIR/.skills-widget.XXXXXX" 2>/dev/null) &&
            printf '%s\n%s\n' "$t_stat" "$tp_skills" > "$memo_tmp" &&
            mv "$memo_tmp" "$skills_memo"
        fi
      fi
    fi
    if [[ "$tp_skills" != "[]" || -n "$skill_name" ]]; then
      skills_json=$(jq -nc \
        --argjson tp "${tp_skills:-[]}" \
        --arg cur "${skill_name:-}" '
        def is_builtin: test("^(clear|compact|reload-plugins|help|exit|quit|model|effort|fast|config|status|permissions|hooks|mcp|plugin|login|logout|doctor|memory|cost|resume|rename|color|vim|theme)$");
        ($tp + (if ($cur | length) > 0 and (($cur | is_builtin) | not) then [{key: "cur", name: $cur, ts: 0}] else [] end))
        | map(select((.name // "") != "" and ((.name | is_builtin) | not)))
        | group_by(.name)
        | map({
            name: .[0].name,
            ts: (map(.ts // 0) | max),
            count: ([.[] | select(.key != "cur") | .key] | unique | length | if . == 0 then 1 else . end)
          })
        | sort_by(-.ts)
      ' 2>/dev/null || echo "[]")
    fi
  fi
  {
    for _ln in 1 2 3; do
      eval "_bgs=( \${S${_ln}_BG[@]+\"\${S${_ln}_BG[@]}\"} ) ; _txs=( \${S${_ln}_TX[@]+\"\${S${_ln}_TX[@]}\"} )"
      _cnt=${#_bgs[@]}
      for ((_i=0; _i<_cnt; _i++)); do
        printf '%s\0%s\0%s\0' "$_ln" "${_bgs[_i]}" "${_txs[_i]}"
      done
    done
  } | perl -CSDA -MJSON::PP -MTime::Local=timegm -e '
    use strict;
    use warnings;
    my ($out_dir, $term, $sid, $cwd, $now, $default_fg_spec, $claude_sub_flag, $cache_idle_ts, $skills_json, $tp_path, $global_only, $auto_mode, $router_mode, $router_static) = @ARGV;
    sub parse_iso {
      my ($s) = @_;
      return 0 unless defined($s) && $s =~ /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})/;
      return eval { timegm($6, $5, $4, $3, $2 - 1, $1) } // 0;
    }
    sub collect_subagents {
      my ($tp) = @_;
      return [] unless defined($tp) && $tp ne "";
      (my $sub_dir = $tp) =~ s/\.jsonl$//;
      $sub_dir .= "/subagents";
      return [] unless -d $sub_dir;
      opendir(my $dh, $sub_dir) or return [];
      my @metas = grep { /\.meta\.json$/ } readdir($dh);
      closedir($dh);
      my @out;
      for my $mf (@metas) {
        my $mp = "$sub_dir/$mf";
        open(my $fh, "<:raw", $mp) or next;
        local $/;
        my $raw = <$fh>;
        close($fh);
        my $m = eval { decode_json($raw) };
        next unless ref($m) eq "HASH";
        next if ($m->{spawnDepth} // 1) >= 2;
        (my $base = $mf) =~ s/\.meta\.json$//;
        my $jp = "$sub_dir/$base.jsonl";
        my @st = stat($jp);
        @st = stat($mp) unless @st;
        my $mtime = $st[9] // 0;
        my $start_ts = $mtime;
        my $model = "";
        if (-f $jp && open(my $jfh, "<:raw", $jp)) {
          my $first = <$jfh>;
          if (defined($first) && $first =~ /"timestamp"\s*:\s*"([^"]+)"/) {
            my $t0 = parse_iso($1);
            $start_ts = $t0 if $t0 > 0;
          }
          my $sz = -s $jp;
          seek($jfh, $sz > 32768 ? $sz - 32768 : 0, 0) if $sz > 32768;
          while (my $line = <$jfh>) {
            if ($line =~ /"requestedModel"\s*:\s*"([^"]+)"/) { $model = $1; }
            elsif ($line =~ /"model"\s*:\s*"([^"<][^"]*)"/) { $model = $1; }
          }
          close($jfh);
        }
        push @out, {
          id => $base,
          agentType => ($m->{agentType} // "subagent"),
          description => ($m->{description} // $base),
          model => $model,
          finished => ($m->{finished} ? JSON::PP::true : JSON::PP::false),
          ts => int($mtime),
          startTs => int($start_ts),
          durationSec => ($mtime >= $start_ts ? int($mtime - $start_ts) : 0),
        };
      }
      @out = sort { $b->{ts} <=> $a->{ts} } @out;
      return \@out;
    }
    my @ansi16 = (
      "#000000", "#800000", "#008000", "#808000", "#000080", "#800080", "#008080", "#c0c0c0",
      "#808080", "#ff0000", "#00ff00", "#ffff00", "#0000ff", "#ff00ff", "#00ffff", "#ffffff"
    );
    sub xterm_hex {
      my ($n) = @_;
      $n = int($n // 0);
      return "#78dce8" if $n == 30;
      return $ansi16[$n] if $n >= 0 && $n < 16;
      if ($n >= 16 && $n <= 231) {
        my $idx = $n - 16;
        my $r = int($idx / 36);
        my $g = int(($idx % 36) / 6);
        my $b = $idx % 6;
        my @rgb = map { $_ ? $_ * 40 + 55 : 0 } ($r, $g, $b);
        return sprintf("#%02x%02x%02x", @rgb);
      }
      if ($n >= 232 && $n <= 255) {
        my $v = ($n - 232) * 10 + 8;
        return sprintf("#%02x%02x%02x", $v, $v, $v);
      }
      return "#ffffff";
    }
    sub spec_to_hex {
      my ($s, $fallback) = @_;
      return $fallback if !defined($s) || $s eq "";
      return sprintf("#%02x%02x%02x", $1, $2, $3) if $s =~ /^(\d+),(\d+),(\d+)$/;
      return xterm_hex($s) if $s =~ /^\d+$/;
      return $fallback;
    }
    my $default_fg = spec_to_hex($default_fg_spec, "#ffffff");
    sub parse_spans {
      my ($tx) = @_;
      my $fg = $default_fg;
      my $bold = JSON::PP::false;
      my @spans;
      while ($tx =~ /\G([^\e]*)(?:\e\[([0-9;]*)m)?/gc) {
        my ($chunk, $codes) = ($1, $2);
        if (defined($chunk) && length($chunk) > 0) {
          if (@spans && $spans[-1]{fg} eq $fg && $spans[-1]{bold} == $bold) {
            $spans[-1]{text} .= $chunk;
          } else {
            push @spans, { text => $chunk, fg => $fg, bold => $bold };
          }
        }
        last unless defined($codes);
        my @p = split /;/, ($codes eq "" ? "0" : $codes);
        my $i = 0;
        while ($i <= $#p) {
          my $c = int($p[$i] // 0);
          if ($c == 0) {
            $fg = $default_fg;
            $bold = JSON::PP::false;
          } elsif ($c == 1) {
            $bold = JSON::PP::true;
          } elsif ($c == 22) {
            $bold = JSON::PP::false;
          } elsif ($c == 38 && ($p[$i+1] // 0) == 5 && defined($p[$i+2])) {
            $fg = xterm_hex($p[$i+2]);
            $i += 2;
          } elsif ($c == 38 && ($p[$i+1] // 0) == 2 && defined($p[$i+4])) {
            $fg = sprintf("#%02x%02x%02x", $p[$i+2], $p[$i+3], $p[$i+4]);
            $i += 4;
          }
          $i++;
        }
      }
      return \@spans;
    }
    local $/ = "\0";
    my @lines = ([], [], []);
    while (defined(my $ln = <STDIN>)) {
      chomp $ln;
      my $bg = <STDIN>; last unless defined $bg; chomp $bg;
      my $tx = <STDIN>; last unless defined $tx; chomp $tx;
      my $idx = int($ln) - 1;
      next unless $idx >= 0 && $idx <= 2;
      my $bg_hex = spec_to_hex($bg, "#3a3a3a");
      my $spans = parse_spans($tx);
      if (lc($bg_hex) eq "#d75f5f") {
        for my $sp (@$spans) {
          if (lc($sp->{fg}) eq "#d70000") {
            $sp->{fg} = "#ffffff";
            $sp->{bold} = JSON::PP::true;
          }
        }
      }
      push @{$lines[$idx]}, {
        bg => $bg_hex,
        spans => $spans
      };
    }
    sub write_atomic {
      my ($path, $data) = @_;
      my $tmp = "$path.tmp.$$";
      if (open my $fh, ">:raw", $tmp) {
        print $fh encode_json($data);
        close $fh;
        rename $tmp, $path or unlink $tmp;
      }
    }
    my @sys = @{$lines[2]} > 1 ? @{$lines[2]}[1 .. $#{$lines[2]}] : ();
    if ((!defined($global_only) || $global_only ne "1") && defined($term) && $term =~ /^[A-Za-z0-9_\/-]+$/) {
      (my $safe = $term) =~ s/\//_/g;
      my $skills_arr = [];
      if (defined($skills_json) && $skills_json ne "") {
        eval { $skills_arr = decode_json($skills_json); };
        $skills_arr = [] unless ref($skills_arr) eq "ARRAY";
      }
      my $subagents_arr = collect_subagents($tp_path);
      write_atomic("$out_dir/$safe.json", {
        terminal => $term,
        session_id => $sid,
        auto_mode => ($auto_mode eq "true" ? JSON::PP::true : JSON::PP::false),
        router_mode => (defined($router_mode) && $router_mode =~ /\A(?:daily|loose|strict)\z/ ? $router_mode : undef),
        router_static => (defined($router_static) && $router_static eq "true" ? JSON::PP::true : JSON::PP::false),
        cwd => $cwd,
        updated_at => int($now),
        cache_idle_ts => ($cache_idle_ts && $cache_idle_ts =~ /^\d+$/ ? int($cache_idle_ts) : 0),
        claude_sub => ($claude_sub_flag ? JSON::PP::true : JSON::PP::false),
        skills => $skills_arr,
        subagents => $subagents_arr,
        # CC hands its env to the statusline, including what cc-pick exported and /pick set mid-session.
        pick => {
          source => $ENV{CC_PICK_SOURCE} // "",
          main => $ENV{ANTHROPIC_MODEL} // "",
          fable => $ENV{ANTHROPIC_DEFAULT_FABLE_MODEL} // "",
          opus => $ENV{ANTHROPIC_DEFAULT_OPUS_MODEL} // "",
          sonnet => $ENV{ANTHROPIC_DEFAULT_SONNET_MODEL} // "",
          haiku => $ENV{ANTHROPIC_DEFAULT_HAIKU_MODEL} // "",
          subagent => $ENV{CLAUDE_CODE_SUBAGENT_MODEL} // "",
        },
        lines => \@lines,
      });
    } elsif (defined($global_only) && $global_only eq "1" && (!defined($term) || $term eq "")) {
      write_atomic("$out_dir/_global.json", {
        updated_at => int($now),
        line2 => $lines[1],
        sys => \@sys,
      });
    }
  ' "$herdr_status_dir" "${HC_TERMINAL_ID:-}" "$session_id" "$cwd" "$NOW_SEC_RENDER" "$VL_FG_TEXT" "$claude_sub" "${idle_ts:-0}" "${skills_json:-[]}" "${transcript_path:-}" "${HERDR_GLOBAL_ONLY:-0}" "$auto_mode" "$router_mode" "$router_static" 2>/dev/null || true
fi
# ----- end Herdr.app bridge -----

if [[ "${HERDR_GLOBAL_ONLY:-0}" == "1" ]]; then
  exit 0
fi

# ----- cc-i18n-proxy web statusline bridge (active when uuid file present) -----
intl_uuid=""
if [[ -n "$cwd" ]]; then
  bridge_key="${CMUX_SURFACE_ID:-}"
  if [[ -z "$bridge_key" && -n "$safe_session_id" ]]; then
    bridge_key="$safe_session_id"
  fi
  if [[ -z "$bridge_key" ]]; then
    bridge_key=$(printf '%s' "$cwd" | shasum -a 256 | cut -c1-12)
  fi
  uuid_file="$HOME/.cc-i18n-proxy/intl-uuid-by-key/$bridge_key.uuid"
  if [[ -f "$uuid_file" ]]; then
    intl_uuid=$(tr -d '[:space:]' < "$uuid_file")
  fi
fi
if [[ -n "$intl_uuid" ]] && [[ "$intl_uuid" =~ ^[a-fA-F0-9]{1,64}$ ]]; then
  out_dir="$CACHE_DIR/by-intl-uuid"
  mkdir -p "$out_dir"
  tmp_file="$out_dir/$intl_uuid.json.tmp.$$"
  final_file="$out_dir/$intl_uuid.json"
  jq --arg l1 "$line1_full" --arg l2 "$line2_full" --arg l3 "$line3_full" \
     '. + {"_lines": [$l1, $l2, $l3]}' \
     <<<"$input" > "$tmp_file" 2>/dev/null \
     && mv "$tmp_file" "$final_file" \
     || rm -f "$tmp_file"
fi
# ----- end bridge -----

# ----- widget-log: 5min throttle, append-only jsonl snapshot -----
# Records all statusline widget values for future analysis. Lives inside
# ~/.claude/projects/ git repo (= claude-session-backups), auto-backed-up
# daily by session-backup launchd job. Append-only policy applies.
#
# METHODOLOGY: statusline is the curation source of truth — when adding,
# removing, or renaming widgets above, update this hook's schema in
# lockstep. The log should always mirror what's currently on screen.
WIDGET_LOG_DIR="$HOME/.claude/projects/widget-log"
WIDGET_LOG_LAST="$CACHE_DIR/.widget-log-last-ts"
NOW_SEC=$(date +%s)
read_widget LAST_SEC .widget-log-last-ts '0'
[[ "$LAST_SEC" =~ ^[0-9]+$ ]] || LAST_SEC=0
if (( NOW_SEC - LAST_SEC >= 300 || NOW_SEC < LAST_SEC )); then
  if [[ -d "$CACHE_DIR" ]]; then
    if wlog_tmp=$(mktemp "$CACHE_DIR/.widget-log-last-ts.XXXXXX" 2>/dev/null); then
      printf '%s' "$NOW_SEC" > "$wlog_tmp" 2>/dev/null && mv "$wlog_tmp" "$WIDGET_LOG_LAST" 2>/dev/null || rm -f "$wlog_tmp"
    fi
  fi
  mkdir -p "$WIDGET_LOG_DIR" 2>/dev/null
  jq -nc \
    --arg ts          "$(date -u +%FT%TZ)" \
    --arg cwd         "$cwd" \
    --arg session_id  "$session_id" \
    --arg model       "$model_name" \
    --arg effort      "$effort_level" \
    --arg cost        "$session_cost_usd" \
    --arg codex_weekly_remaining_pct "$CODEX_WEEKLY_REMAINING_PCT" \
    --arg codex_weekly_used_pct "$CODEX_WEEKLY_USED_PCT" \
    --arg codex_weekly_reset_at "$CODEX_WEEKLY_RESET_AT" \
    --arg codex_active_account "$CODEX_ACTIVE_ACCOUNT" \
    --arg codex_5h_used_pct "$CODEX_5H_USED_PCT" \
    --arg codex_avail_seats "$CODEX_AVAIL_SEATS" \
    --arg codex_total_seats "$CODEX_TOTAL_SEATS" \
    --arg codex_free_avail_seats "$CODEX_FREE_AVAIL_SEATS" \
    --arg codex_free_total_seats "$CODEX_FREE_TOTAL_SEATS" \
    --arg grok_weekly_used_pct "$GROK_WEEKLY_USED_PCT" \
    --arg grok_weekly_reset_at "$GROK_WEEKLY_RESET_AT" \
    --arg grok_bot_used_pct "$GROK_BOT_USED_PCT" \
    --arg grok_bot_reset_at "$GROK_BOT_RESET_AT" \
    --arg devin_1d_used_pct "$DEVIN_1D_USED_PCT" \
    --arg devin_7d_used_pct "$DEVIN_7D_USED_PCT" \
    --arg devin_avail_seats "$DEVIN_AVAIL_SEATS" \
    --arg devin_total_seats "$DEVIN_TOTAL_SEATS" \
    --arg devin_balance_usd "$DEVIN_BALANCE_USD" \
    --arg cache_hit   "${hit:-}" \
    --arg cache_idle  "${idle:-}" \
    --arg cache_compactions "${compactions:-0}" \
    --arg tps         "$tps" \
    --arg tps_decode  "$tps_decode" \
    --arg ttft        "$ttft" \
    --arg ctx_pct     "$ctx_used_pct" \
    --arg ctx_tokens  "$ctx_used_tokens" \
    --arg skill       "$skill_name" \
    --arg subagents   "$subagents_fmt" \
    --arg git_branch  "$git_branch_fmt" \
    --arg git_ab      "$git_ab_fmt" \
    --arg runaway     "$runaway" \
    --arg cpu         "$cpu" \
    --arg thermals    "$thermals" \
    --arg free_mem    "$free_mem" \
    --arg disk        "$disk" \
    --arg battery     "$battery" \
    --arg line1       "$line1_full" \
    --arg line2       "$line2_full" \
    --arg line3       "$line3_full" \
    '$ARGS.named' \
    >> "$WIDGET_LOG_DIR/$(date +%Y-%m).jsonl" 2>/dev/null || true
fi
# ----- end widget-log -----
