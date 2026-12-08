# Rail data and attribution

The bundled rail catalog uses **Trenord** data published by **Regione Lombardia Open Data** under **CC BY 4.0**. The official catalog metadata identifies the license as `CC_40_BY`. The archive identifies Trenord as publisher. Source and license checked 8 December 2026. [Catalog](https://www.dati.lombardia.it/Mobilit-e-trasporti/Orario-Ferroviario-Regionale-Gtfs/3z4k-mxz9) · [Catalog metadata](https://www.dati.lombardia.it/api/views/3z4k-mxz9) · [License](https://creativecommons.org/licenses/by/4.0/)

## Bundled catalog

- [The shipped JSON](../server/trenord-catalog.json) contains 59 named railway routes and 492 distinct station names. It includes regional and suburban services. It is available on startup, including in browser preview and Android demo.
- The importer takes named GTFS rail routes with scheduled stops. It excludes substitute bus routes and the generic Trenord route without a line designation. For each line it collects distinct published station names across service patterns and sorts them for lookup. A specific train may serve a subset of those stations.
- The original synthetic journeys remain available for the demonstration and previous reports. Existing S3 and R17 identifiers are preserved.
- The shipped archive was downloaded on 8 December 2026. Its published service span is **26 July–12 December 2026** and its SHA-256 is `b4296f145b42ccb35c26085470ff4b3fd5dffe533251c0aab312312a73820ad6`. The catalog is a static schedule reference and remains usable for older cases after expiry. [Official archive](https://www.dati.lombardia.it/download/3z4k-mxz9/application/zip)

## Refresh locally

Run from the repository root with the same `DIMA_DATA_DIR` as the running server. The default cache is `data/transit.json`.

```bash
./dima transit refresh
./dima transit status
```

A successful refresh writes a local snapshot with the retrieved archive's calendar span, timestamp and checksum. Newer local data takes precedence for matching route IDs. Bundled routes remain available to identify earlier cases. A failed refresh leaves the previous cache in place. `GET /transit/source` exposes attribution, dates, checksum and freshness. `GET /journeys` supplies the route choices.

A future real-time integration requires confirmed access and redistribution terms for Trenord's E015 GTFS real-time feed. The local prototype uses the independently downloaded public static archive. [E015 catalog entry](https://www.e015.regione.lombardia.it/site/api-detail?id=347)


## Collection points

The storage selector includes the two My Link Points named in Trenord's public guidance, at Milano Cadorna and Milano Porta Garibaldi. The original demonstration storage names remain available for the synthetic walkthrough and existing records. The operator writes case-specific collection instructions after verifying ownership. Check the operator's published instructions for a real loss. [Official lost-property guidance](https://www.trenord.it/en/assistance/services/lost-property/)
