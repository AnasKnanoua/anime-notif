# BackupTooOld / OffsiteBackupTooOld — les sauvegardes ne se font plus

**Sévérité :** critical (aucune sauvegarde depuis 26 h), warning (aucune copie hors du VPS depuis 7 jours)
**Impact utilisateur :** aucun tout de suite. Mais si le VPS est perdu, les abonnements le sont aussi.

---

## Fonctionnement

| Quoi                                 | Où                               | Quand                                     |
| ------------------------------------ | -------------------------------- | ----------------------------------------- |
| `scripts/backup.sh` crée une archive | VPS, `~/backups` (7 gardées)     | cron, 4 h UTC                             |
| `scripts/fetch-backup.sh` la copie   | PC, `~/backups/anime-notif` (14) | minuteur systemd, 12 h 30 ou à l'allumage |

Chaque script écrit la date de sa réussite dans `deploy/monitoring/textfile/` sur le VPS.
node-exporter la lit, et Prometheus alerte si elle devient trop ancienne.

Les archives sont chiffrées. Seule la clé privée `~/.config/sops/age/keys.txt` les ouvre : en garder
une copie dans le gestionnaire de mots de passe.

## Diagnostic et résolution

**`BackupTooOld`** — sur le VPS :

```bash
tail -20 ~/backups/backup.log
```

| Message                                          | Action                                                |
| ------------------------------------------------ | ----------------------------------------------------- |
| `Mo libres sur ..., minimum`                     | Suivre [disk-full.md](disk-full.md)                   |
| `subscriptions.json illisible, invalide ou vide` | Restaurer les abonnements (voir plus bas)             |
| `impossible d'écrire .../backup.prom`            | La sauvegarde existe ; vérifier les droits du dossier |
| Rien de récent                                   | Le cron ne tourne plus : `crontab -l`                 |

Puis relancer `~/anime-notif/scripts/backup.sh`.

**`OffsiteBackupTooOld`** — sur le PC :

```bash
~/Documents/projets/anime-notif/scripts/fetch-backup.sh
journalctl --user -u anime-notif-fetch-backup -n 30
```

## Restaurer uniquement les abonnements

`restore.sh` écrase tout l'état. Pour un `subscriptions.json` abîmé, ne remplacer que lui.

Sur le PC, extraire le fichier de la dernière copie et le contrôler :

```bash
ARCHIVE=$(ls ~/backups/anime-notif/*.age | tail -1)
age --decrypt -i ~/.config/sops/age/keys.txt "$ARCHIVE" \
  | tar xzO --wildcards '*/subscriptions.json' > ~/subscriptions.restaure.json
python3 -m json.tool ~/subscriptions.restaure.json > /dev/null && echo "JSON valide"
scp ~/subscriptions.restaure.json OracleVPS:
```

Sur le VPS, garder l'ancien fichier de côté avant de le remplacer :

```bash
cd ~/anime-notif/deploy
docker compose stop web worker
cp ../data/subscriptions.json ../data/subscriptions.json.abime
cp ~/subscriptions.restaure.json ../data/subscriptions.json
docker compose start web worker
```

Supprimer ensuite les deux `subscriptions.restaure.json` : ils contiennent des webhooks en clair.

Les épisodes sortis depuis la sauvegarde seront notifiés une seconde fois : c'est normal.

## Installer la copie automatique sur le PC

```bash
mkdir -p ~/.config/systemd/user
cp infra/systemd/anime-notif-fetch-backup.* ~/.config/systemd/user/
systemctl --user daemon-reload
systemctl --user enable --now anime-notif-fetch-backup.timer
systemctl --user list-timers anime-notif-fetch-backup.timer
```
