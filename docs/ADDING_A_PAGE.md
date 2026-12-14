# Add a page

Five files, in this order. Each step fails loudly if you skip it, and the failure
names the step — but they are not written down anywhere else, and an agent
reading only the `AGENTS.md` table has to guess the sequence. This is that
sequence, and it is the one this repo's own pages were added with.

The example adds a **Reports** page with one text field. Substitute names; do not
substitute shapes. `Reports` is deliberately not a page that exists here: the
point is the *shape*, and a worked example that also ships would drift out of
sync with the tree the moment either changed. Every shape below is copied from
`src/Page/Home.elm` and `src/Model.elm` as they are today.

## 1. `src/Model.elm` — a field, and a `*Model` record

The model is one flat record. A page gets a field, never its own `Model` type.

```elm
type alias Model =
    { home : HomeModel
    , account : AccountModel
    , orderDetail : OrderDetailModel
    , reports : ReportsModel      -- add
    }

type alias ReportsModel =         -- add
    { note : String }

init : Model
init =
    { home = { orders = RemoteData.NotAsked, draft = "" }
    , account = { email = Nothing, draft = "", error = Nothing }
    , orderDetail = { order = Nothing, quantity = "1" }
    , reports = { note = "" }     -- add
    }
```

If the page needs message types, add **constructors to the one `Msg` type**:

```elm
type Msg
    = ...
    | UpdatedReportNote String    -- add; past-tense fact, not an instruction
```

Then export the new record from the module header
(`Model exposing (…, ReportsModel)`), or the slice cannot name its own state.

## 2. `src/Model.elm` — every new constructor is *produced*

`Factory.NoDeadMessage` requires each `Msg` constructor to be an argument of some
expression. Writing the constructor in step 1 and nothing else fails check 1 with
a message naming the constructor. Step 4 produces it.

## 3. `src/Page/<Name>.elm` — the slice

No `init`, no local `Msg`, no local `Model`. Two functions, and the `update` case
is exhaustive against the app `Msg`.

```elm
module Page.Reports exposing (update, view)

import Design.Tokens as Tokens
import Html exposing (Html)
import Model exposing (Model, Msg(..), ReportsModel)

withReports : Model -> (ReportsModel -> ReportsModel) -> Model
withReports model change =
    { model | reports = change model.reports }

update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        UpdatedReportNote note ->
            ( withReports model (\reports -> { reports | note = note }), Cmd.none )

        _ ->
            ( model, Cmd.none )

view : Model -> Html Msg
view model =
    Tokens.column
        [ Tokens.h1 "Reports"
        , Tokens.textInput
            { onChange = UpdatedReportNote
            , text = model.reports.note
            , label = "Note"
            }
        , Tokens.p model.reports.note
        ]
```

The `_ ->` catch-all is not a hole: the slice cannot receive another page's
message, because there is only one `Msg` type and no wrapper constructors.

Styling: use `Tokens.*` only. `Attr.style` and `Attr.class` fail check 1, and a
class written in a form the Tailwind extractor cannot read (a `List.map`, a
parameter, a spliced list) fails it too — see ADR 0024. If a page needs a new
class, add a named token to `Design.Tokens` rather than spelling it here.

**Arrange with a primitive, not with `gap` classes.** The five arrangements are:

| Token | Use |
| --- | --- |
| `Tokens.stack space children` | a vertical rhythm; `space` is `Tokens.SpaceS0`…`SpaceS8` |
| `Tokens.column children` | `stack` at the default spacing |
| `Tokens.row children` | a horizontal pair that must not wrap (label + value) |
| `Tokens.cluster align children` | a wrapping row (toolbar, tag list); `align` is `Tokens.AlignStart`/`AlignCenter`/`AlignEnd` |
| `Tokens.sidebar space aside children` | main region plus an aside that folds above it when narrow |
| `Tokens.columns count children` | equal columns; `count` is `Tokens.OneColumn`…`FourColumns` |
| `Tokens.frame measure children` | a centred reading measure; `measure` is `Tokens.MeasureProse`/`MeasureNarrow`/`MeasureWide` |

The `Space`, `Align`, `ColumnCount` and `Measure` arguments are **closed types,
not `Theme.Spacing`**, and that is not stylistic. `Tw.gap spacing` with `spacing`
a function parameter is an application, and the extractor emits nothing for it:
a `stack` taking `Theme.Spacing` once rendered `gap-4` for an argument of `S5`,
because the only `gap-4` in the CSS came from a different literal. A `case` over
a closed type has one literal per branch, which the extractor reads and
`Factory.ClassesAreLiteral` accepts (ADR 0024).

## 4. `src/Update.elm` — dispatch

```elm
import Page.Reports as Reports          -- add

update msg model =
    case msg of
        ...
        UpdatedReportNote _ ->           -- add
            Reports.update msg model
```

The root `case` is exhaustive over the single `Msg`, so forgetting this is a
compile error — but check 1 fails first, because the new constructor has no
producer yet.

## 5. `app/Route/<Name>.elm` — the route, aliasing the app model

This is the step people get wrong. `Model` and `Msg` **alias** the app's. A custom
type here is rejected by `Factory.NoRouteState`.

```elm
module Route.Reports exposing (ActionData, Data, Model, Msg, RouteParams, route)

import BackendTask exposing (BackendTask)
import Design.Tokens
import Effect
import FatalError exposing (FatalError)
import Head
import Html
import Head.Seo as Seo
import Model as AppModel
import Page.Reports as Reports
import Pages.Url
import PagesMsg exposing (PagesMsg)
import RouteBuilder exposing (App, StatefulRoute)
import Shared
import Update
import UrlPath
import View exposing (View)

type alias Model = AppModel.Model      -- alias, never `type Model =`
type alias Msg = AppModel.Msg          -- alias, never `type Msg =`

type alias RouteParams = {}
type alias Data = {}
type alias ActionData = {}

route : StatefulRoute RouteParams Data ActionData Model Msg
route =
    RouteBuilder.single
        { head = head
        , data = data
        }
        |> RouteBuilder.buildWithLocalState
            { view = view
            , update = update
            , init = init
            , subscriptions = subscriptions
            }

data : BackendTask FatalError Data
data =
    BackendTask.succeed Data

init : App Data ActionData RouteParams -> Shared.Model -> ( Model, Effect.Effect Msg )
init _ _ =
    ( AppModel.init, Effect.none )

update : App Data ActionData RouteParams -> Shared.Model -> Msg -> Model -> ( Model, Effect.Effect Msg )
update _ _ msg model =
    let
        ( next, cmd ) =
            Update.update msg model
    in
    ( next, Effect.fromCmd cmd )

subscriptions : RouteParams -> UrlPath.UrlPath -> Shared.Model -> Model -> Sub Msg
subscriptions _ _ _ _ =
    Sub.none

head : App Data ActionData RouteParams -> List Head.Tag
head _ =
    Seo.summary
        { canonicalUrlOverride = Nothing
        , siteName = "Factory Starter"
        , image =                            -- NOT `Nothing`: `summary` needs a Seo.Image
            { url = [ "images", "icon-png.png" ] |> UrlPath.join |> Pages.Url.fromPath
            , alt = "logo"
            , dimensions = Nothing
            , mimeType = Nothing
            }
        , description = "Reports"
        , locale = Nothing
        , title = "Reports"
        }
        |> Seo.website

view : App Data ActionData RouteParams -> Shared.Model -> Model -> View (PagesMsg Msg)
view _ _ model =
    { title = "Reports"
    , body =
        [ Design.Tokens.layout
            [ Html.map PagesMsg.fromMsg (Reports.view model) ]
        ]
    }
```

`head`'s `image` field is the one trap: `Nothing` is a type error, and the error
message points at the whole record rather than the field. Every existing route
shows the shape; copy it.

## 6. Verify

```bash
npm run format
npm run verify
```

If check 1 fails with `Factory.NoDeadMessage`, step 4 is missing. If check 7
fails with a type mismatch in `Seo.summary`, the route's `image` is `Nothing`.

## What you do not need to touch

- `elm.json` — nothing installed changes for a page.
- `review/rendered-types.json` — only a new *dependency* goes there.
- `canary/` — only a new *rule* goes there.

## Wiring from another page

A link to the new page goes through `Design.Tokens.link`:

```elm
Tokens.link { label = "Reports", path = [ "reports" ] }
```

That split path becomes `/reports`. Navigation between pages is the browser's; the
model is re-initialised per route, which is why anything that must persist belongs
in the URL or a backend (see `docs/GUARANTEES.md`, "State does not survive
navigation").
