module Page.Home exposing (update, view)

{-|

@docs update, view

-}

import Design.Tokens as Tokens
import Domain.Money as Money
import Domain.Order exposing (Order)
import Element exposing (Element)
import Model exposing (HomeModel, Model, Msg(..))
import Requests
import Shared.RemoteData as RemoteData


withHome : Model -> (HomeModel -> HomeModel) -> Model
withHome model change =
    { model | home = change model.home }


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        ClickedReloadOrders ->
            ( withHome model (\home -> { home | orders = RemoteData.Loading })
            , Requests.loadOrders
            )

        SucceededLoadOrders orders ->
            ( withHome model (\home -> { home | orders = RemoteData.Success orders })
            , Cmd.none
            )

        FailedLoadOrders error ->
            ( withHome model (\home -> { home | orders = RemoteData.Failure error })
            , Cmd.none
            )

        UpdatedDraft value ->
            ( withHome model (\home -> { home | draft = value }), Cmd.none )

        _ ->
            ( model, Cmd.none )


view : Model -> Element Msg
view model =
    Tokens.page
        [ Tokens.h1 "Orders"
        , Tokens.column
            [ case model.home.orders of
                RemoteData.NotAsked ->
                    Tokens.button ClickedReloadOrders "Load orders"

                RemoteData.Loading ->
                    Tokens.p "Loading…"

                RemoteData.Failure error ->
                    Tokens.p ("Failed: " ++ error)

                RemoteData.Success orders ->
                    let
                        shown =
                            filterOrders model.home.draft orders
                    in
                    if List.isEmpty shown then
                        Tokens.p ("No orders match \"" ++ model.home.draft ++ "\"")

                    else
                        Tokens.column (List.map orderRow shown)
            ]
        , Tokens.textInput
            { onChange = UpdatedDraft
            , text = model.home.draft
            , label = "Search"
            }
        ]


filterOrders : String -> List Order -> List Order
filterOrders query orders =
    let
        needle =
            String.trim query
    in
    if String.isEmpty needle then
        orders

    else
        List.filter
            (\order -> String.contains needle (String.fromInt order.id))
            orders


orderRow : Order -> Element msg
orderRow order =
    Tokens.card
        [ Tokens.p ("Order " ++ String.fromInt order.id)
        , Tokens.p (Money.format order.total)
        , Tokens.link
            { label = "View order"
            , path = [ "order", String.fromInt order.id ]
            }
        ]
