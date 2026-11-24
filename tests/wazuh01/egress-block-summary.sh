#!/usr/bin/env bash
# egress-block-summary.sh — gom dòng [UFW EGRESS BLOCK] (kernel log) theo PROTO + cổng/ICMP type + đích.
# Chạy KHÔNG cần root (user thuộc nhóm adm đọc được journal). Không in MAC / IP nguồn.
#   egress-block-summary.sh            từ lúc boot
#   egress-block-summary.sh EPOCH      từ thời điểm EPOCH (giây)
# LOG của iptables không ghi tiến trình → phân loại tiến trình phải suy luận (SP1 §8.4).
set -uo pipefail
if [[ -n "${1:-}" ]]; then SINCE=(--since "@$1"); else SINCE=(-b); fi
journalctl -k "${SINCE[@]}" --no-pager -o cat 2>/dev/null | grep '\[UFW EGRESS BLOCK\]' | awk '
{ p=""; q=""; d=""; o="";
  for (i=1;i<=NF;i++) {
    if ($i ~ /^PROTO=/) p=substr($i,7);
    else if ($i ~ /^DPT=/) q="dpt " substr($i,5);
    else if ($i ~ /^TYPE=/ && q=="") q="icmp type " substr($i,6);
    else if ($i ~ /^DST=/) d=substr($i,5);
    else if ($i ~ /^OUT=/) o=substr($i,5);
  }
  k=o" "p" "q; n[k]++; if (!(k in dst)) dst[k]=d; else if (index(dst[k], d)==0 && length(dst[k])<160) dst[k]=dst[k]","d }
END { total=0; for (k in n) { printf "%5d  %-28s  %s\n", n[k], k, dst[k]; total+=n[k] }; printf "%5d  TỔNG\n", total }' | sort -rn
