// src/shared/anime-site.js
// ─────────────────────────────────────────────────────────────────────────────
// SEUL endroit du code qui connaît l'adresse de VoirAnime.
//
// Le site change de domaine de temps en temps, mais le chemin des pages
// (/anime/<slug>/) reste le même. On ne fait donc confiance qu'au chemin
// des URLs enregistrées, et on y colle le domaine actuel au moment de l'utiliser.
//
// Quand le site déménage : modifier ANIME_SITE_URL dans le .env, rien d'autre.
// ─────────────────────────────────────────────────────────────────────────────

const SITE_URL = new URL(process.env.ANIME_SITE_URL || 'https://voiranime.cx').origin;

/**
 * Remplace le domaine d'une URL par le domaine actuel du site.
 * "https://voir-anime.to/anime/x/" → "https://voiranime.cx/anime/x/"
 */
function toCurrentSite(animeUrl, siteUrl = SITE_URL) {
  return siteUrl + new URL(animeUrl).pathname;
}

/** Vrai si l'URL est une page d'anime du site actuel. */
function isAnimeUrl(animeUrl, siteUrl = SITE_URL) {
  if (!URL.canParse(animeUrl)) return false;
  const { origin, pathname } = new URL(animeUrl);
  return origin === siteUrl && /^\/anime\/[^/]+\/?$/.test(pathname);
}

/** Slug d'un anime ("mushoku-tensei-3") : son identifiant, quel que soit le domaine. */
function animeSlug(animeUrl) {
  return new URL(animeUrl).pathname.replace(/^\/anime\//, '').replace(/\/$/, '');
}

module.exports = { SITE_URL, toCurrentSite, isAnimeUrl, animeSlug };
