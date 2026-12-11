module Route.Index exposing
    ( ActionData, Data, Model, Msg, route
    , RouteParams
    )

{-|

@docs ActionData, Data, Model, Msg, route

-}

import BackendTask exposing (BackendTask)
import Design.Tokens
import Effect
import Element
import FatalError exposing (FatalError)
import Head
import Head.Seo as Seo
import Model as AppModel
import Page.Account as Account
import Page.Home as Home
import Pages.Url
import PagesMsg exposing (PagesMsg)
import RouteBuilder exposing (App, StatefulRoute)
import Shared
import Update
import UrlPath
import View exposing (View)


type alias Model =
    AppModel.Model


type alias Msg =
    AppModel.Msg


type alias RouteParams =
    {}


type alias Data =
    {}


type alias ActionData =
    {}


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


init :
    App Data ActionData RouteParams
    -> Shared.Model
    -> ( Model, Effect.Effect Msg )
init _ _ =
    ( AppModel.init, Effect.none )


update :
    App Data ActionData RouteParams
    -> Shared.Model
    -> Msg
    -> Model
    -> ( Model, Effect.Effect Msg )
update _ _ msg model =
    let
        ( next, cmd ) =
            Update.update msg model
    in
    ( next, Effect.fromCmd cmd )


subscriptions :
    RouteParams
    -> UrlPath.UrlPath
    -> Shared.Model
    -> Model
    -> Sub Msg
subscriptions _ _ _ _ =
    Sub.none


head :
    App Data ActionData RouteParams
    -> List Head.Tag
head _ =
    Seo.summary
        { canonicalUrlOverride = Nothing
        , siteName = "Factory Starter"
        , image =
            { url = [ "images", "icon-png.png" ] |> UrlPath.join |> Pages.Url.fromPath
            , alt = "logo"
            , dimensions = Nothing
            , mimeType = Nothing
            }
        , description = "An Elm codebase shaped so that an agent cannot drift it."
        , locale = Nothing
        , title = "Factory Starter"
        }
        |> Seo.website


view :
    App Data ActionData RouteParams
    -> Shared.Model
    -> Model
    -> View (PagesMsg Msg)
view _ _ model =
    { title = "Factory Starter"
    , body =
        [ Design.Tokens.layout
            (Element.column [ Element.spacing 32, Element.width Element.fill ]
                [ Element.map PagesMsg.fromMsg (Account.view model)
                , Element.map PagesMsg.fromMsg (Home.view model)
                ]
            )
        ]
    }
