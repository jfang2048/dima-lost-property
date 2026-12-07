# Product research and scope

Reviewed 7 December 2026. This is a DIMA coursework prototype for the Trenord lost-property scenario.

## What comparable services do

| Service | Observed feature | Decision for this project |
| --- | --- | --- |
| SBB | An online report can be checked or edited. SBB notifies the passenger when an item is matched and again when it is ready for collection. The report guide prompts for exterior appearance and then contents. | Show a dated progress history inside the passenger's existing case view. Guide passengers to put appearance in the description and an ownership clue in the private field. Keep access tied to the passenger account. [SBB reporting guide](https://www.sbb.ch/en/help-and-contact/lost-found-office/submit-loss-report.html) · [SBB status guide](https://www.sbb.ch/en/help-and-contact/lost-found-office/check-status-of-loss-report.html) |
| Deutsche Bahn | The report form asks for a precise description, shows suggested items and informs the passenger when their item has been found. Its help page directs customers to the responsible operator when another carrier manages their train. | Keep suggestions internal to operators for FR5. Put scope and the official Trenord help channel near the form, so a passenger knows where to go with an actual loss. [DB lost and found](https://int.bahn.de/en/help/contact/lost-luggage) |
| Transport for London | TfL exposes a public entry point for lost-item enquiries and explains how to reclaim an item. | Keep the help affordance short and reuse the case detail screen for next steps. Reclaim fees and courier arrangements are separate service policies. [TfL lost property](https://tfl.gov.uk/contact-us/lost-property) |
| Trenord | The public service directs passengers to the Contact Center and names My Link Points at Milano Cadorna and Milano Porta Garibaldi for recovery. It also describes transfer of unclaimed items to the Comune di Milano. | Link to official guidance and let the operator confirm collection instructions in the case. Public versions of the guidance describe the holding period differently, so confirm the cutoff and transfer rules with the service owner before adding any automatic deadline. [Trenord English guidance](https://www.trenord.it/en/assistance/services/lost-property/) · [Trenord Italian guidance](https://www.trenord.it/assistenza/servizi/oggetti-smarriti/) |

## Changes in the prototype

1. **Private case progress.** Show dated milestones for submission, review, reopening, readiness and closure. Store events alongside case changes so the timeline reflects committed actions. An operator still decides ownership and confirms the handover. Events expose a status and time without exposing candidate inventory, verification notes or ownership clues. An old case can show its known milestones without inventing intermediate events.
2. **Refreshable public journey reference.** Use a scoped snapshot from Regione Lombardia's Trenord GTFS Schedule dataset as journey context. The portal metadata identifies Trenord as the provider and lists CC BY 4.0. Record attribution, derivation and freshness. A refresh command can prepare a local snapshot outside the app request path, so a network error leaves the last successful data available and the synthetic demo still runs offline. Scheduled GTFS supplies reference data about the planned service. Live train position, actual arrivals and trip disruptions belong to a separate data feed. [Regional catalog](https://www.dati.lombardia.it/Mobilit-e-trasporti/Orario-Ferroviario-Regionale-Gtfs/3z4k-mxz9) · [Official license metadata](https://www.dati.lombardia.it/api/views/3z4k-mxz9) · [Trenord E015 feed description](https://www.e015.regione.lombardia.it/site/api-detail?id=347)
3. **Guidance inside existing screens.** Prioritize examples for describing appearances and private distinguishing details. The report form includes a dialog with the official Trenord help address. The cases and inventory use the Milan-inspired visual system. Leave public item galleries, payment, courier flows, identity-document uploads and external inventory synchronization outside the course scope.

Keep one Flutter app, one FastAPI server and SQLite. Use a standard feed at the boundary, a narrowly scoped local snapshot and explicit API responses. The collected evidence belongs in [testing.md](testing.md), including test results and checks still pending. [Visual design](../DESIGN.md)

## Course alignment

| Course source | Implementation and evidence |
| --- | --- |
| *TreNord.pdf*, pp. 11–14 | FR1 records the loss and journey. FR2 records the find and photo. FR3 provides explainable suggestions. FR4 preserves operator verification, collection and closure. FR5 restricts passenger-visible progress to the passenger's own case. The live demonstration takes one case from loss to closure and distinguishes a proposed match from verified ownership. |
| *Introduction.pdf*, pp. 6–9, 20, 34–35 | Show the app on a real device or emulator and present a short design and testing account. The implementation uses a client/server boundary, an external data source and an email adapter, adaptive layout and tests. The native photo-processing isolate demonstrates concurrent work. Browser preview supports inspection of the same interface. |
| *Flutter.pdf* and labs 3–5 | Keep remote JSON, errors and asynchronous loading in repositories/providers. Reuse the narrow and wide layouts. Keep private-case authorization on the server. These patterns support the existing course requirements and provide clear evidence to discuss at the demo. |

## Information to request from Trenord

- **Operating process and handover rules.** Ask for a blank intake form or field dictionary, the roles that can see each field, examples of verification evidence with synthetic values, pickup locations, handover conditions, and the difference between physical custody duration and digital record retention. Ask how rejected candidates, unclaimed items and municipal transfer are recorded.
- **Access for integration testing.** If the project advances beyond coursework, request a named technical contact, a sandbox with synthetic records, interface documentation, and written approval for the scope of any closed integration. Ask whether the public GTFS identifies trips at the granularity staff actually use and whether either an operational trip reference or authorized realtime endpoint is needed.
- **Evaluation evidence.** Prefer aggregate counts or a small set of approved, fully synthetic or de-identified examples to test ambiguous matches. Ask the owner to specify which fields may be used, where the material may be stored, who may access it, and how long retention is allowed. Passenger identities, case exports, private photos and credentials stay outside the repository.

Coursework can use synthetic reports, finds and photos together with the attributed open journey data. Confirm any use of operational records with the data owner before collecting them.
