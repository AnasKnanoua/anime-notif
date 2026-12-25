# DiskSpaceLow / DiskSpaceCritical — le disque du VPS se remplit

**Sévérité :** warning à 80 %, critical à 90 %
**Impact utilisateur :** à 100 %, les conteneurs ne peuvent plus redémarrer → site en 502.

---

## Diagnostic

```bash
ssh OracleVPS
df -h /
sudo du -xh --max-depth=3 / 2>/dev/null | sort -h | tail -25
docker system df
sudo sh -c 'du -sh /var/lib/docker/volumes/* | sort -h | tail'
ls -lh ~/backups /tmp
```

## Résolution

Du plus sûr au plus délicat :

```bash
sudo sh -c 'rm -rf /var/cache/dnf/*'   # cache de paquets, retéléchargé au besoin
docker builder prune -f                # cache de build
docker image prune -f                  # images sans nom
```

À 100 %, commencer par `rm` : `dnf clean` et `docker prune` ont eux-mêmes besoin d'écrire.

**Ne pas lancer** `docker system prune -a` ni `--volumes` : un conteneur arrêté par la
panne serait supprimé avec son image, et les volumes contiennent des données.

Si un conteneur refuse de redémarrer avec `unable to find user node` :

```bash
cd ~/anime-notif/deploy
docker compose build --pull --no-cache web worker
docker compose up -d --force-recreate --no-deps web worker
```

## Historique

**25/12/2026** — `metrics.js` créait des séries Prometheus pour chaque URL testée par les
bots (94 % des séries). Prometheus a atteint 5,8 Go, recopiés chaque nuit dans les
sauvegardes. Celle de 4 h UTC a rempli le disque (30 Go utilisables sur 100). Corrigé par :
label de route borné, Prometheus limité à 1 Go et exclu des sauvegardes, partition
agrandie, alertes disque.
