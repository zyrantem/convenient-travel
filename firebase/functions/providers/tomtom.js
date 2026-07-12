const TOMTOM_SEARCH = 'https://api.tomtom.com/search/2/search';

const DEFAULT_BIAS = { lat: 51.1079, lon: 17.0385, radius: 50000 };

/**
 * TomTom fuzzy search (typeahead) -> normalized autocomplete suggestions.
 */
async function autocomplete(apiKey, input) {
  const q = typeof input === 'string' ? input.trim() : '';
  if (q.length < 2) return { suggestions: [] };

  const params = new URLSearchParams({
    key: apiKey,
    typeahead: 'true',
    limit: '5',
    countrySet: 'PL',
    language: 'pl-PL',
    lat: String(DEFAULT_BIAS.lat),
    lon: String(DEFAULT_BIAS.lon),
    radius: String(DEFAULT_BIAS.radius),
  });

  const url = `${TOMTOM_SEARCH}/${encodeURIComponent(q)}.json?${params}`;
  const r = await fetch(url);
  const data = await r.json();

  if (!r.ok) {
    const err = data?.errorText ?? data?.detailedError?.message ?? 'TomTom search failed';
    throw new Error(err);
  }

  const suggestions = (data.results ?? [])
    .map((item) => {
      const addr = item.address ?? {};
      const mainText =
        addr.streetName ??
        addr.municipalitySubdivision ??
        addr.municipality ??
        item.poi?.name ??
        '';
      const secondaryParts = [
        addr.municipality,
        addr.countrySubdivision,
        addr.country,
      ].filter(Boolean);
      const secondaryText = [...new Set(secondaryParts)].join(', ');
      const description =
        item.address?.freeformAddress ??
        [mainText, secondaryText].filter(Boolean).join(', ');

      return {
        placeId: item.id ?? '',
        description,
        mainText: mainText || description.split(',')[0]?.trim() || description,
        secondaryText: secondaryText || description.split(',').slice(1).join(',').trim(),
      };
    })
    .filter((s) => s.description);

  return { suggestions };
}

module.exports = { autocomplete };
