#!/usr/bin/env bash
set -u

BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOG_DIR="$BASE_DIR/logs"
mkdir -p "$LOG_DIR"

# Ambang batas kelainan proses (bisa disesuaikan saat uji coba)
CPU_THRESHOLD=50.0
MEM_THRESHOLD=30.0

echo "=========================================="
echo "   PENGAWAS PROSES LINUX (TOP 5 CPU)      "
echo "=========================================="
printf "%-4s %-8s %-20s %-6s %-6s %-6s\n" "NO" "PID" "NAMA PROSES" "STAT" "%CPU" "%MEM"
echo "------------------------------------------"

# Ambil 5 proses teratas berdasarkan %CPU lalu simpan ke array
mapfile -t TOP_PROCS < <(ps -eo pid=,comm=,stat=,%cpu=,%mem= --sort=-%cpu | head -n 5)

if [[ ${#TOP_PROCS[@]} -eq 0 ]]; then
    echo "Tidak ada proses aktif yang ditemukan."
    exit 1
fi

for i in "${!TOP_PROCS[@]}"; do
    read -r pid comm stat cpu mem <<< "${TOP_PROCS[$i]}"
    printf "%-4s %-8s %-20s %-6s %-6s %-6s\n" "$((i+1))" "$pid" "$comm" "$stat" "$cpu" "$mem"
done

echo "------------------------------------------"
read -rp "Pilih nomor proses yang ingin di-snapshot (1-5): " PILIHAN

# Validasi input user (harus angka 1 sampai 5)
if ! [[ "$PILIHAN" =~ ^[1-5]$ ]] || [[ "$PILIHAN" -gt "${#TOP_PROCS[@]}" ]]; then
    echo "[ERROR] Input tidak valid. Masukkan angka 1 sampai ${#TOP_PROCS[@]}."
    exit 1
fi

IDX=$((PILIHAN - 1))
read -r SEL_PID SEL_COMM SEL_STAT SEL_CPU SEL_MEM <<< "${TOP_PROCS[$IDX]}"

# Bersihkan nama proses agar aman dipakai sebagai nama file
SAFE_NAME=$(echo "$SEL_COMM" | tr -cs '[:alnum:]_-' '_' | sed 's/^_//;s/_$//')
[[ -z "$SAFE_NAME" ]] && SAFE_NAME="proses"

TIMESTAMP_FILE=$(date +"%d_%m_%Y_%H_%M_%S")
TIMESTAMP_LOG=$(date +"%Y-%m-%d %H:%M:%S %Z")
OUT_FILE="$LOG_DIR/${SAFE_NAME}_${TIMESTAMP_FILE}.txt"

# Cek ulang kondisi real-time proses saat snapshot diambil
LIVE_INFO=$(ps -p "$SEL_PID" -o pid=,ppid=,stat=,%cpu=,%mem=,etimes=,comm= 2>/dev/null)

if [[ -z "$LIVE_INFO" ]]; then
    STATUS_PROSES="TIDAK AKTIF (Proses sudah selesai sebelum snapshot diambil)"
    ANALISIS="ANOMALI / EDGE CASE: PID $SEL_PID ($SEL_COMM) sudah keluar dari tabel proses."
    DETAIL_LIVE="PID=$SEL_PID | COMM=$SEL_COMM | STATUS=TERMINATED"
else
    read -r L_PID L_PPID L_STAT L_CPU L_MEM L_ETIMES L_COMM <<< "$LIVE_INFO"
    STATUS_PROSES="AKTIF"
    DETAIL_LIVE="PID=$L_PID | PPID=$L_PPID | STAT=$L_STAT | %CPU=$L_CPU | %MEM=$L_MEM | UptimeProses=${L_ETIMES}s | COMM=$L_COMM"

    # Analisis kelainan proses (CPU tinggi, RAM tinggi, atau status Z/D/T)
    IS_HIGH=$(awk -v c="$L_CPU" -v m="$L_MEM" -v ct="$CPU_THRESHOLD" -v mt="$MEM_THRESHOLD" \
        'BEGIN { if (c+0 > ct+0 || m+0 > mt+0) print 1; else print 0 }')

    if [[ "$L_STAT" == Z* ]]; then
        ANALISIS="KELAINAN TERDETEKSI: Proses berstatus Zombie (Z) - menunggu parent (PPID $L_PPID) membaca exit status."
    elif [[ "$L_STAT" == D* ]]; then
        ANALISIS="KELAINAN TERDETEKSI: Proses Uninterruptible Sleep (D) - potensi tertahan pada operasi I/O."
    elif [[ "$IS_HIGH" -eq 1 ]]; then
        ANALISIS="KELAINAN TERDETEKSI: Penggunaan resource melebihi ambang batas (CPU > ${CPU_THRESHOLD}% atau MEM > ${MEM_THRESHOLD}%)."
    else
        ANALISIS="NORMAL: Penggunaan resource dan status proses berada dalam batas wajar."
    fi
fi

# Tulis hasil snapshot ke file log
{
    echo "=== SNAPSHOT PENGAWAS PROSES ==="
    echo "Waktu Pengamatan : $TIMESTAMP_LOG"
    echo "Host             : $(hostname)"
    echo "Kondisi Target   : $STATUS_PROSES"
    echo "Detail Proses    : $DETAIL_LIVE"
    echo "Hasil Analisis   : $ANALISIS"
    echo ""
    echo "[Beban Sistem (uptime)]"
    uptime
    echo ""
    echo "[Ringkasan Memori (free -h)]"
    free -h
} > "$OUT_FILE"

echo ""
echo "[SUKSES] Snapshot tersimpan di: $OUT_FILE"
echo "Hasil Analisis: $ANALISIS"