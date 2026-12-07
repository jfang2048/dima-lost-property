# Design

## Source of truth

Active on 7 December 2026 for the DIMA lost-property Flutter app on Android and in the local browser preview. The [system design](docs/design.md) and [product research](docs/product-research.md) describe the behavior and course requirements.

- The original Milan Metro coordinated architecture and signage with a clear hierarchy and repeated horizontal bands. The app translates that principle to a consistent header and aligned content. [ADI Design Museum](https://www.adidesignmuseum.org/en/collection/setting-up-and-signage-for-the-milan-underground/) · [Italia Geniale catalogue, p. 138](https://www.adidesignmuseum.org/static/upload/ita/italia_geniale_agg-mag2023.pdf#page=138)
- ATM distinguishes services by named line and color. The app keeps the actual S3 and R17 identifiers and assigns color to case state only. [ATM network map](https://www.atm.it/it/AltriServizi/Trasporto/Documents/schema_rete_metro.pdf)
- Designers Italia identifies Titillium as the primary typeface of its public-service design system. This project bundles the open Titillium Web cuts locally. [Designers Italia typography](https://designers.italia.it/design-system/fondamenti/tipografia/) · [Font source and licence](https://github.com/google/fonts/tree/main/ofl/titilliumweb)

## Brand

Direct, practical and recognisable as a coursework prototype. Use the existing synthetic railway photograph, Material icons and an original name. ATM and Trenord marks and official interfaces are outside the visual identity.

## Product goals

Make it easy to recognise the current task, understand the case's state and decide what to do next. Preserve role boundaries, native photo entry, the basic reporting form and the tested return workflow.

## Personas and jobs

Passengers report a lost item and check their case. Staff register finds and inspect inventory. Operators review matches, confirm ownership and record a return.

## Information architecture

The current task sits in the app bar. Destinations use an icon and short label. Forms group item details, journey and time, and staff storage when relevant. Case detail keeps collection instructions and recent milestones within the same view.

## Design principles

Use a consistent straight accent and align edges across screens. Use typography and spacing to communicate hierarchy. State names carry the meaning alongside color.

## Visual language

Use a deep rail red (`#A22236`), charcoal text (`#242526`), ivory canvas (`#F5F3EE`) and white working surfaces. Blue supports neutral information, amber marks review, green marks collection readiness, and slate marks completion. Titillium Web regular, semibold and bold cover body, controls and headings. Use restrained 6–10 px radii, thin dividers, Material icons and ordinary platform motion.

## Components

The shared Flutter theme owns app bars, navigation, field outlines, buttons and cards. Section labels group fields. Status markers in cases and inventory pair a named state with an indicator. The wide sign-in view uses the existing fictitious train-interior photo.

## Accessibility

Use WCAG AA contrast as a visual target. Keep persistent field labels, visible keyboard focus, icon tooltips where needed, labeled navigation and text for every state. Keep forms and dialogs scrollable and use platform text scaling.

## Responsive behavior

Keep bottom navigation below 600 logical pixels, with an adaptive rail and split details from 600. Show the sign-in image only from 840 logical pixels. Narrow forms stack and keep primary actions reachable by scrolling.

## Interaction states

Keep the existing loading, validation, retry, disabled, empty and success states. Make review, collection and completion distinguishable in the detail view. The public rail-data status continues to describe snapshot freshness.

## Content voice

Retain short English UI labels and Italian station names. Use concrete operator and passenger language. The course-prototype label identifies the demonstration context.

## Implementation constraints

Flutter Material 3, local assets, no runtime font service and no additional UI dependency. Reuse shared theme and widgets across Android and web. Check the existing tests, the browser views and the native return workflow.

## Open questions

- [ ] Course team to confirm whether an Italian-language interface should become a separate deliverable.
