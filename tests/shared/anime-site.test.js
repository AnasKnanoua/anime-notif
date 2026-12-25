const { toCurrentSite, isAnimeUrl, animeSlug } = require('../../src/shared/anime-site');

const NOUVEAU = 'https://nouveau-voiranime.tv';

describe('anime-site', () => {
  it("remplace l'ancien domaine par le domaine actuel", () => {
    expect(toCurrentSite('https://voiranime.cx/anime/aoashi-2/', NOUVEAU)).toBe(
      'https://nouveau-voiranime.tv/anime/aoashi-2/',
    );
  });

  it('accepte une page anime du site actuel', () => {
    expect(isAnimeUrl('https://nouveau-voiranime.tv/anime/aoashi-2/', NOUVEAU)).toBe(true);
    expect(isAnimeUrl('https://nouveau-voiranime.tv/anime/aoashi-2', NOUVEAU)).toBe(true);
  });

  it('refuse un autre domaine, une autre page ou un texte quelconque', () => {
    expect(isAnimeUrl('https://autre-site.com/anime/aoashi-2/', NOUVEAU)).toBe(false);
    expect(isAnimeUrl('https://nouveau-voiranime.tv/contact/', NOUVEAU)).toBe(false);
    expect(isAnimeUrl('nimporte quoi', NOUVEAU)).toBe(false);
  });

  it('donne le même slug quel que soit le domaine', () => {
    expect(animeSlug('https://voir-anime.to/anime/aoashi-2/')).toBe('aoashi-2');
    expect(animeSlug('https://nouveau-voiranime.tv/anime/aoashi-2')).toBe('aoashi-2');
  });
});
