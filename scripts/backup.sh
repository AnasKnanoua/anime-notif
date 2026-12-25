#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# Sauvegarde de l'état d'Anime Notif : fichiers + volumes Docker.
# Le backup est chiffré avec age avant d'être stocké.
#
# Usage : ./scripts/backup.sh
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail

cd "$(dirname "$0")/.."
PROJECT_ROOT="$(pwd)"

# ── Configuration ────────────────────────────────────────────────────────────
BACKUP_DIR="${BACKUP_DIR:-$HOME/backups}"
TIMESTAMP=$(date '+%Y%m%d_%H%M%S')
BACKUP_NAME="anime-notif_${TIMESTAMP}"
WORK_DIR="/tmp/${BACKUP_NAME}"

# Clé publique age pour chiffrer (récupère-la depuis ~/.config/sops/age/keys.txt)
AGE_PUBLIC_KEY="${AGE_PUBLIC_KEY:-age1taeuuvysdpgy9lccadwl0g45qfjvcqp5dsfjn6pxkfufkuutf9ts9valqt}"

# Dossier lu par node-exporter : c'est ainsi que Prometheus connaît la date de
# la dernière sauvegarde réussie (alerte BackupTooOld).
METRICS_DIR="${METRICS_DIR:-$PROJECT_ROOT/deploy/monitoring/textfile}"

log() { echo "[$(date '+%H:%M:%S')] $*"; }

if [ -z "$AGE_PUBLIC_KEY" ]; then
  echo "FATAL: AGE_PUBLIC_KEY non défini (clé publique age pour chiffrer)"
  exit 1
fi

BACKUP_FILE="$BACKUP_DIR/${BACKUP_NAME}.tar.gz.age"

# Exécuté à CHAQUE sortie du script, succès ou échec : une sauvegarde ratée
# ne laisse ni fichiers en clair dans /tmp, ni archive tronquée.
cleanup() {
  rm -rf "$WORK_DIR" "/tmp/${BACKUP_NAME}.tar.gz" "${BACKUP_FILE}.partial"
}
trap cleanup EXIT

# Refuser de démarrer si le disque est presque plein : mieux vaut une
# sauvegarde manquée qu'un site en panne.
MIN_FREE_MB="${MIN_FREE_MB:-2048}"
for dir in /tmp "$HOME"; do
  free_mb=$(df --output=avail -m "$dir" | tail -1 | tr -d ' ')
  if [ "$free_mb" -lt "$MIN_FREE_MB" ]; then
    log "FATAL: ${free_mb} Mo libres sur $dir, minimum ${MIN_FREE_MB} Mo"
    exit 1
  fi
done

mkdir -p "$BACKUP_DIR" "$WORK_DIR"

# ── 1. Sauvegarder subscriptions.json ────────────────────────────────────────
log "Sauvegarde de subscriptions.json..."
# Un fichier corrompu ne doit pas chasser les bonnes sauvegardes par rotation :
# on s'arrête, et l'alerte BackupTooOld prévient.
if ! python3 -c 'import json, sys; d = json.load(open(sys.argv[1])); sys.exit(not (isinstance(d, list) and d))' \
  "$PROJECT_ROOT/data/subscriptions.json" 2>/dev/null; then
  log "FATAL: subscriptions.json illisible, invalide ou vide"
  exit 1
fi
cp "$PROJECT_ROOT/data/subscriptions.json" "$WORK_DIR/subscriptions.json"

# ── 2. Sauvegarder les volumes Docker ────────────────────────────────────────
# On lance un conteneur temporaire qui monte le volume et l'archive.
backup_volume() {
  local volume=$1
  local output=$2
  log "Sauvegarde du volume $volume..."
  docker run --rm \
    -v "${volume}:/source:ro" \
    -v "${WORK_DIR}:/backup" \
    alpine tar czf "/backup/${output}" -C /source . 2>/dev/null || \
    log "  (volume $volume absent ou vide, ignoré)"
}

backup_volume "anime-notif_grafana-data" "grafana-data.tar.gz"
# Prometheus n'est pas sauvegardé : métriques volumineuses et jetables.

# Uptime Kuma stocke ses données dans data/uptime-kuma (bind mount)
if [ -d "$PROJECT_ROOT/data/uptime-kuma" ]; then
  log "Sauvegarde d'Uptime Kuma..."
  tar czf "$WORK_DIR/uptime-kuma.tar.gz" -C "$PROJECT_ROOT/data" uptime-kuma
fi

# ── 3. Archiver le tout ──────────────────────────────────────────────────────
log "Création de l'archive..."
tar czf "/tmp/${BACKUP_NAME}.tar.gz" -C /tmp "$BACKUP_NAME"

# ── 4. Chiffrer avec age ─────────────────────────────────────────────────────
log "Chiffrement..."
age --encrypt --recipient "$AGE_PUBLIC_KEY" \
  --output "${BACKUP_FILE}.partial" \
  "/tmp/${BACKUP_NAME}.tar.gz"

# ── 5. Valider : le nom final n'apparaît que si l'archive est complète ───────
mv "${BACKUP_FILE}.partial" "$BACKUP_FILE"

# Signaler la réussite à Prometheus. Écriture puis renommage : node-exporter ne
# lit jamais un fichier à moitié écrit. Un échec ici n'annule pas la sauvegarde.
METRIC_FILE="$METRICS_DIR/backup.prom"
if echo "anime_notif_backup_last_success_timestamp_seconds $(date +%s)" > "$METRIC_FILE.tmp" &&
  chmod 644 "$METRIC_FILE.tmp" && mv "$METRIC_FILE.tmp" "$METRIC_FILE"; then
  log "Date de réussite transmise à Prometheus"
else
  log "ATTENTION: impossible d'écrire $METRIC_FILE"
fi

# ── 6. Rotation : garder les 7 dernières sauvegardes ─────────────────────────
log "Rotation des anciennes sauvegardes..."
ls -t "$BACKUP_DIR"/anime-notif_*.tar.gz.age 2>/dev/null | tail -n +8 | xargs -r rm --

log "✅ Sauvegarde terminée : $BACKUP_FILE"
log "   Taille : $(du -h "$BACKUP_FILE" | cut -f1)"
