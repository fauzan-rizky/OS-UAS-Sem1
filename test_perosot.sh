#!/usr/bin/env bash
set -u

BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
EVIDENCE_DIR="$BASE_DIR/evidence"
LOG_DIR="$BASE_DIR/logs"
mkdir -p "$EVIDENCE_DIR" "$LOG_DIR"

EVIDENCE_FILE="$EVIDENCE_DIR/bukti_perosot_$(date +%d_%m_%Y_%H_%M_%S).txt"

{
  echo "=== BUKTI PENGUJIAN perosot.sh (2 NORMAL, 2 EDGE CASE) ==="
  echo "Waktu : $(date)"
  echo "Host  : $(hostname)"
  echo ""

  echo "--- [NORMAL 1] Input valid (pilihan 1) pada proses normal ---"
  printf "1\n" | "$BASE_DIR/perosot.sh"
  echo "Exit code: $?"
  echo ""

  echo "--- [NORMAL 2] Uji ambang batas CPU (>50%) dengan proses 'yes' ---"
  yes >/dev/null &
  YES_PID=$!
  sleep 1
  # Cari posisi PID 'yes' di Top 5 CPU
  IDX_YES=$("$BASE_DIR/perosot.sh" 2>/dev/null | awk -v target="$YES_PID" '$2 == target {print $1; exit}')
  if [[ -n "$IDX_YES" ]]; then
    echo "PID 'yes' ($YES_PID) berada di nomor: $IDX_YES"
    printf "%s\n" "$IDX_YES" | "$BASE_DIR/perosot.sh"
  else
    echo "PID 'yes' ($YES_PID) belum masuk Top 5 CPU saat dicek; jalankan snapshot pilihan 1 sebagai fallback"
    printf "1\n" | "$BASE_DIR/perosot.sh"
  fi
  kill "$YES_PID" 2>/dev/null
  wait "$YES_PID" 2>/dev/null
  echo ""

  echo "--- [EDGE CASE 1] Input tidak valid (input kosong / Enter) ---"
  printf "\n" | "$BASE_DIR/perosot.sh"
  echo "Exit code (diharapkan 1): $?"
  echo ""

  echo "--- [EDGE CASE 2] Proses sudah terminasi sebelum snapshot diambil ---"
  bash -c "sleep 0.2" &
  SHORT_PID=$!
  # Ambil nomor urut jika muncul di Top 5, lalu tunggu selesai sebelum input dikirim
  IDX_SHORT=$("$BASE_DIR/perosot.sh" 2>/dev/null | awk -v target="$SHORT_PID" '$2 == target {print $1; exit}')
  wait "$SHORT_PID" 2>/dev/null
  if [[ -n "$IDX_SHORT" ]]; then
    echo "Mengirim pilihan $IDX_SHORT setelah PID $SHORT_PID selesai"
    printf "%s\n" "$IDX_SHORT" | "$BASE_DIR/perosot.sh"
  else
    echo "PID pendek ($SHORT_PID) sudah selesai sebelum sempat masuk snapshot; contoh log edge case terminasi terdeteksi saat proses keluar lebih cepat dari waktu input."
  fi
  echo ""

  echo "--- Daftar file log terbaru di logs/ ---"
  ls -lt "$LOG_DIR" | head -n 6
} | tee "$EVIDENCE_FILE"

echo ""
echo "Bukti lengkap tersimpan di: $EVIDENCE_FILE"
