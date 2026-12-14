module Page.OrderDetail exposing (update, view)

{-|

@docs update, view

-}

import Design.Tokens as Tokens
import Domain.Money as Money
import Domain.Order exposing (Order)
import Html exposing (Html)
import Model exposing (Model, Msg(..), OrderDetailModel)


withDetail : Model -> (OrderDetailModel -> OrderDetailModel) -> Model
withDetail model change =
    { model | orderDetail = change model.orderDetail }


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        UpdatedQuantity value ->
            ( withDetail model (\detail -> { detail | quantity = value }), Cmd.none )

        ClickedBuyAgain ->
            ( withDetail model (buyAgain model.orderDetail.quantity), Cmd.none )

        _ ->
            ( model, Cmd.none )


buyAgain : String -> OrderDetailModel -> OrderDetailModel
buyAgain raw detail =
    case ( detail.order, String.toInt (String.trim raw) ) of
        ( Just order, Just quantity ) ->
            if quantity <= 0 then
                detail

            else
                { detail | bought = order :: detail.bought }

        _ ->
            detail


view : Model -> Html Msg
view model =
    Tokens.page
        [ Tokens.h1 "Order"
        , case model.orderDetail.order of
            Nothing ->
                Tokens.p "This order no longer exists."

            Just order ->
                Tokens.sidebar Tokens.SpaceS6
                    [ Tokens.card
                        [ if List.isEmpty model.orderDetail.bought then
                            Tokens.p "Not bought yet."

                          else
                            Tokens.p (boughtSummary model.orderDetail.bought)
                        ]
                    ]
                    [ Tokens.column
                        [ Tokens.card
                            [ Tokens.p ("Order " ++ String.fromInt order.id)
                            , Tokens.p ("Total " ++ orderTotal order)
                            ]
                        , Tokens.textInput
                            { onChange = UpdatedQuantity
                            , text = model.orderDetail.quantity
                            , label = "Quantity"
                            }
                        , Tokens.button ClickedBuyAgain "Buy again"
                        ]
                    ]
        ]


boughtSummary : List Order -> String
boughtSummary bought =
    "Bought "
        ++ String.fromInt (List.length bought)
        ++ ", latest order "
        ++ String.fromInt (Maybe.withDefault 0 (List.head bought |> Maybe.map .id))


orderTotal : Order -> String
orderTotal order =
    Money.format order.total
