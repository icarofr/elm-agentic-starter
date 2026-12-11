# 0012 — The demo ships a real backend

## Context

The starter's Home page called `GET /api/orders` while `app/Api.elm` returned
`routes = []`. The demo therefore rendered "Failed: Server returned 404." on its
own happy path. The one thing a starter must not do is lie about working, and a
demo whose happy path is an error teaches an agent the wrong shape.

## Decision

`src/Catalog.elm` is a pure, in-repo fixture. `app/Api.elm` serves it as JSON, so
`/api/orders` returns real data. The order detail route's `preRender` renders a
page per order at build time.

The fixture lives in `src/` rather than inline in `Api.elm` so that three
consumers with nothing else in common can share it: the API, the route's
pre-render, and the view tests. A fixture only the API can see cannot be reused,
and a starter's fixture exists to be replaced.

## Consequences

- Every documented route works on a fresh clone, including the API.
- Gate check 8 asserts a declared API route wrote a real JSON body, so the `[]`
  version cannot return: a declaration with no body fails.
- Swapping the fixture for a database changes one file, because nothing else
  knows where the data comes from.
