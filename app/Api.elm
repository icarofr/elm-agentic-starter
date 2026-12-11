module Api exposing (routes)

{-|

@docs routes

-}

import ApiRoute exposing (ApiRoute)
import BackendTask exposing (BackendTask)
import Catalog
import Domain.Order
import FatalError exposing (FatalError)
import Html exposing (Html)
import Json.Encode as Encode
import Route exposing (Route)


routes :
    BackendTask FatalError (List Route)
    -> (Maybe { indent : Int, newLines : Bool } -> Html Never -> String)
    -> List (ApiRoute ApiRoute.Response)
routes _ _ =
    [ orders ]


orders : ApiRoute ApiRoute.Response
orders =
    ApiRoute.succeed
        (Domain.Order.encodeList Catalog.all
            |> Encode.encode 0
            |> BackendTask.succeed
        )
        |> ApiRoute.literal "api"
        |> ApiRoute.slash
        |> ApiRoute.literal "orders"
        |> ApiRoute.single
