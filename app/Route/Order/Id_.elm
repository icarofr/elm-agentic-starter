module Route.Order.Id_ exposing (ActionData, Data, Model, Msg, RouteParams, route)

{-|

@docs ActionData, Data, Model, Msg, RouteParams, route

-}

import BackendTask exposing (BackendTask)
import Catalog
import Design.Tokens
import Domain.Order exposing (Order)
import Effect
import Element
import FatalError exposing (FatalError)
import Head
import Head.Seo as Seo
import Model as AppModel
import Page.OrderDetail as OrderDetail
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
    { id : String }


type alias Data =
    Order


type alias ActionData =
    {}


route : StatefulRoute RouteParams Data ActionData Model Msg
route =
    RouteBuilder.preRender
        { data = data
        , pages = pages
        , head = head
        }
        |> RouteBuilder.buildWithLocalState
            { view = view
            , update = update
            , init = init
            , subscriptions = subscriptions
            }


data : RouteParams -> BackendTask FatalError Data
data routeParams =
    case Catalog.byId routeParams.id of
        Just order ->
            BackendTask.succeed order

        Nothing ->
            BackendTask.fail (FatalError.fromString "No order with that id")


pages : BackendTask FatalError (List RouteParams)
pages =
    BackendTask.succeed (List.map (\order -> { id = String.fromInt order.id }) Catalog.all)


init :
    App Data ActionData RouteParams
    -> Shared.Model
    -> ( Model, Effect.Effect Msg )
init app _ =
    let
        base =
            AppModel.init
    in
    ( { base | orderDetail = { order = Just app.data, quantity = "1", bought = [] } }
    , Effect.none
    )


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


head : App Data ActionData RouteParams -> List Head.Tag
head app =
    Seo.summary
        { canonicalUrlOverride = Nothing
        , siteName = "Factory Starter"
        , image =
            { url = [ "images", "icon-png.png" ] |> UrlPath.join |> Pages.Url.fromPath
            , alt = "logo"
            , dimensions = Nothing
            , mimeType = Nothing
            }
        , description = "Order " ++ String.fromInt app.data.id
        , locale = Nothing
        , title = "Order " ++ String.fromInt app.data.id
        }
        |> Seo.website


view :
    App Data ActionData RouteParams
    -> Shared.Model
    -> Model
    -> View (PagesMsg Msg)
view _ _ model =
    { title = "Order"
    , body =
        [ Design.Tokens.layout
            (Element.column [ Element.spacing 32, Element.width Element.fill ]
                [ Element.map PagesMsg.fromMsg (OrderDetail.view model) ]
            )
        ]
    }
