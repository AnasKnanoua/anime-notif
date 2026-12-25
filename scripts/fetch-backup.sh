#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# Copie la dernière sauvegarde du VPS vers ce PC, et prouve qu'elle est lisible.
#
# À lancer sur le PC de développement, PAS sur le VPS :
#     ./scripts/fetch-backup.sh
#
# C'est le PC qui vient chercher (« pull ») : le VPS n'a aucun accès au PC. Un
# VPS piraté ou en panne ne peut donc pas effacer les copies.
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail

REMOTE="${REMOTE:-OracleVPS}"
LOCAL_DIR="${LOCAL_DIR:-$HOME/backups/anime-notif}"
AGE_KEY_FILE="${AGE_KEY_FILE:-$HOME/.config/sops/age/keys.txt}"
KEEP="${KEEP:-14}"
SSH_OPTS=(-o BatchMode=yes -o ConnectTimeout=15)

log() { echo "[$(date '+%H:%M:%S')] $*"; }
fatal() {
  log "FATAL: $*"
  exit 1
}

[ -f "$AGE_KEY_FILE" ] || fatal "clé privée age absente ($AGE_KEY_FILE)"
mkdir -p "$LOCAL_DIR"

# ── 1. Trouver la dernière sauvegarde ────────────────────────────────────────
# Le nom contient la date : l'ordre alphabétique est l'ordre chronologique.
NAME=$(ssh -T "${SSH_OPTS[@]}" "$REMOTE" \
  'cd ~/backups && ls -1 | grep "^anime-notif_.*\.tar\.gz\.age$" | sort | tail -1') ||
  fatal "connexion à $REMOTE impossible"

# Ce nom vient d'une autre machine : on le contrôle avant de s'en servir comme
# chemin, sinon « ../../quelque-chose » écrirait ailleurs sur ce PC.
[[ "$NAME" =~ ^anime-notif_[0-9]{8}_[0-9]{6}\.tar\.gz\.age$ ]] ||
  fatal "aucune sauvegarde valide sur $REMOTE"

TARGET="$LOCAL_DIR/$NAME"
if [ -f "$TARGET" ]; then
  log "Déjà à jour : $NAME"
  exit 0
fi

# ── 2. Copier ────────────────────────────────────────────────────────────────
trap 'rm -f "$TARGET.partial"' EXIT
log "Copie de $NAME..."
scp -q "${SSH_OPTS[@]}" "$REMOTE:backups/$NAME" "$TARGET.partial"

# ── 3. Vérifier ──────────────────────────────────────────────────────────────
# Déchiffre et lit toute l'archive en mémoire : rien n'est écrit en clair.
log "Vérification..."
COUNT=$(age --decrypt --identity "$AGE_KEY_FILE" "$TARGET.partial" |
  tar xzO --wildcards '*/subscriptions.json' |
  python3 -I -c 'import json, sys; d = json.load(sys.stdin); assert isinstance(d, list) and d; print(len(d))' 2>/dev/null) ||
  fatal "archive illisible ou abonnements absents, copie rejetée"

# Le nom final n'apparaît que si la copie est complète et vérifiée.
mv "$TARGET.partial" "$TARGET"

# ── 4. Garder les KEEP copies les plus récentes ──────────────────────────────
find "$LOCAL_DIR" -maxdepth 1 -name 'anime-notif_*.tar.gz.age' | sort | head -n -"$KEEP" | xargs -r rm --

# ── 5. Dire à Prometheus qu'une copie existe hors du VPS ─────────────────────
# Si cette copie s'arrête, l'alerte OffsiteBackupTooOld prévient sur Discord.
ssh -T "${SSH_OPTS[@]}" "$REMOTE" \
  'cd ~/anime-notif/deploy/monitoring/textfile &&
   echo "anime_notif_backup_offsite_timestamp_seconds $(date +%s)" > offsite.prom.tmp &&
   chmod 644 offsite.prom.tmp && mv offsite.prom.tmp offsite.prom' ||
  log "ATTENTION: date de copie non transmise à Prometheus"

log "✅ $NAME copiée et vérifiée ($COUNT abonnements)"
