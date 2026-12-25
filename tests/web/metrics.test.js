const { routeLabel } = require('../../src/web/metrics');

describe('routeLabel', () => {
  it('utilise la route Express quand elle existe', () => {
    const req = { route: { path: '/api/subscriptions' }, path: '/api/subscriptions' };
    expect(routeLabel(req, { statusCode: 200 })).toBe('/api/subscriptions');
  });

  it('regroupe toutes les URLs inconnues sous un seul label', () => {
    const labels = ['/wp-login.php', '/.env', '/admin'].map((path) =>
      routeLabel({ path }, { statusCode: 404 }),
    );
    expect(new Set(labels)).toEqual(new Set(['inconnue']));
  });

  it('regroupe les fichiers statiques', () => {
    expect(routeLabel({ path: '/' }, { statusCode: 200 })).toBe('statique');
  });
});
