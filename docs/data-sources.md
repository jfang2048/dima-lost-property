# Rail data and attribution

The optional transit catalog uses **Trenord** data published by **Regione Lombardia Open Data** under **CC BY 4.0**. The official catalog metadata identifies the license as `CC_40_BY`. The archive identifies Trenord as publisher. Source and license checked 7 December 2026. [Catalog](https://www.dati.lombardia.it/Mobilit-e-trasporti/Orario-Ferroviario-Regionale-Gtfs/3z4k-mxz9) · [Catalog metadata](https://www.dati.lombardia.it/api/views/3z4k-mxz9) · [License](https://creativecommons.org/licenses/by/4.0/)

## What the importer uses

- It downloads the official static GTFS archive only when requested. It groups train trips for S3 and R17 by ordered stop pattern and keeps the most common pattern for each line. It exposes these alongside the original demonstration journeys. The identifiers of the two GTFS lines stay fixed across refreshes.
- It stores a JSON snapshot with the selected lines, the calendar span for their published services, the retrieval time and the archive SHA-256. A refresh replaces the snapshot after successful parsing. The last snapshot remains available offline, including an expired snapshot for historical lookup.
- The dates describe the published schedule range. The route names and stop patterns help passengers and staff label a lost-property case. The refresh status gives the retrieval date and published calendar span.
- The importer reads the archive in memory and writes the derived JSON in the local data directory. Case records and photos remain in the existing private stores.

After installing the server dependencies, use the commands below from the repository root with the same `DIMA_DATA_DIR` as the running server. The default cache is `data/transit.json`.

```bash
./dima transit refresh
./dima transit status
```

The snapshot can be inspected with a plain text editor or a JSON tool. `GET /transit/source` exposes its source, attribution, retrieval time, date range, checksum and status. Status reflects whether the feed is missing, upcoming, current or expired relative to the date in Italy. `GET /journeys` supplies the route selection to the existing forms.

## Live verification

On 7 December 2026 the official archive downloaded and parsed successfully. The selected published service span was 26 July to 12 December 2026. S3 had 13 stops and R17 had 15 stops in their representative patterns. The archive SHA-256 was `b4296f145b42ccb35c26085470ff4b3fd5dffe533251c0aab312312a73820ad6`. These values describe that refresh and can change with the next archive. [Official archive](https://www.dati.lombardia.it/download/3z4k-mxz9/application/zip)

A future real-time integration requires confirmed access and redistribution terms for Trenord's E015 GTFS real-time feed. The local prototype uses the independently downloaded public static archive. [E015 catalog entry](https://www.e015.regione.lombardia.it/site/api-detail?id=347)


## Collection points

The storage selector includes the two My Link Points named in Trenord's public guidance, at Milano Cadorna and Milano Porta Garibaldi. The original demonstration storage names remain available for the synthetic walkthrough and existing records. The operator writes case-specific collection instructions after verifying ownership. Check the operator's published instructions for a real loss. [Official lost-property guidance](https://www.trenord.it/en/assistance/services/lost-property/)
