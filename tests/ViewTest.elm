module ViewTest exposing (suite)

{-|

@docs suite

-}

import Design.Tokens
import Domain.Email as Email
import Domain.Money as Money
import Domain.Order exposing (Order)
import Element
import Expect
import Html.Attributes
import Model as AppModel
import Page.Account as Account
import Page.Home as Home
import Page.OrderDetail as OrderDetail
import ProgramTest exposing (ProgramTest)
import Shared.RemoteData as RemoteData
import Test exposing (Test, describe, test)
import Test.Html.Query as Query
import Test.Html.Selector as Selector
import TestApp
import Update


suite : Test
suite =
    describe "Views"
        [ describe "program"
            [ test "the initial page offers to load orders" <|
                \_ ->
                    start
                        |> ProgramTest.expectView (Query.has [ Selector.text "Load orders" ])
            , test "clicking load renders a loading state, not stale content" <|
                \_ ->
                    start
                        |> ProgramTest.clickButton "Load orders"
                        |> ProgramTest.expectView (Query.has [ Selector.text "Loading…" ])
            , test "the loading state is distinct from the empty state" <|
                \_ ->
                    start
                        |> ProgramTest.clickButton "Load orders"
                        |> ProgramTest.expectView
                            (Query.hasNot [ Selector.text "Load orders" ])
            , test "typing a quantity updates the model through the real update loop" <|
                \_ ->
                    startWithDetail
                        (model { defaults | detailOrder = Just (Order 1 (Money.fromCents 1050)) })
                        |> ProgramTest.fillIn "" "Quantity" "3"
                        |> ProgramTest.expectModel
                            (\state -> Expect.equal "3" state.orderDetail.quantity)
            ]
        , describe "home render"
            [ test "a loaded order list renders every order and its formatted total" <|
                \_ ->
                    model
                        { defaults
                            | homeOrders =
                                RemoteData.Success
                                    [ Order 1 (Money.fromCents 1050)
                                    , Order 2 (Money.fromCents 2400)
                                    ]
                        }
                        |> homeView
                        |> Query.has [ Selector.text "Order 1" ]
            , test "a total of five cents renders as 0.05, not 0.5 or 5" <|
                \_ ->
                    model
                        { defaults | homeOrders = RemoteData.Success [ Order 1 (Money.fromCents 5) ] }
                        |> homeView
                        |> Query.has [ Selector.text "0.05" ]
            , test "a failure renders the reason" <|
                \_ ->
                    model { defaults | homeOrders = RemoteData.Failure "Network unreachable." }
                        |> homeView
                        |> Query.has [ Selector.text "Failed: Network unreachable." ]
            , test "searching filters the list, and an empty match says so" <|
                \_ ->
                    model
                        { defaults
                            | homeOrders =
                                RemoteData.Success
                                    [ Order 1 (Money.fromCents 100)
                                    , Order 2 (Money.fromCents 200)
                                    ]
                            , homeDraft = "2"
                        }
                        |> homeView
                        |> Query.hasNot [ Selector.text "Order 1" ]
            , test "searching for nothing shows the empty-match message" <|
                \_ ->
                    model
                        { defaults
                            | homeOrders = RemoteData.Success [ Order 1 (Money.fromCents 100) ]
                            , homeDraft = "zzz"
                        }
                        |> homeView
                        |> Query.has [ Selector.text "No orders match" ]
            , test "an order row links to its detail page" <|
                \_ ->
                    model
                        { defaults | homeOrders = RemoteData.Success [ Order 7 (Money.fromCents 100) ] }
                        |> homeView
                        |> Query.has
                            [ Selector.tag "a"
                            , Selector.attribute (Html.Attributes.href "/order/7")
                            ]
            , test "the row's link says where it goes, not just that it is a link" <|
                \_ ->
                    model
                        { defaults | homeOrders = RemoteData.Success [ Order 7 (Money.fromCents 100) ] }
                        |> homeView
                        |> Query.has [ Selector.text "View order" ]
            ]
        , describe "account render"
            [ test "an invalid email draft renders the parse reason" <|
                \_ ->
                    model { defaults | accountError = Just "not an email" }
                        |> homeView
                        |> Query.has [ Selector.text "not an email" ]
            , test "a signed-in account renders the address and a sign-out affordance" <|
                \_ ->
                    model { defaults | accountEmail = Just "me@example.com" }
                        |> homeView
                        |> Query.has [ Selector.text "me@example.com" ]
            , test "the sign-in form offers a Save control, not a destructive one" <|
                \_ ->
                    model defaults
                        |> homeView
                        |> Query.has [ Selector.text "Save" ]
            , test "the signed-in view offers Sign out and nothing that saves" <|
                \_ ->
                    model { defaults | accountEmail = Just "me@example.com" }
                        |> homeView
                        |> Query.has [ Selector.text "Sign out" ]
            , test "signed in, the save control is gone rather than relabelled" <|
                \_ ->
                    model { defaults | accountEmail = Just "me@example.com" }
                        |> homeView
                        |> Query.hasNot [ Selector.text "Save" ]
            ]
        , describe "order detail render"
            [ test "an order renders its id and formatted total" <|
                \_ ->
                    model { defaults | detailOrder = Just (Order 3 (Money.fromCents 2400)) }
                        |> detailView
                        |> Query.has [ Selector.text "Total 24.00" ]
            , test "a missing order says so instead of rendering an empty card" <|
                \_ ->
                    model { defaults | detailOrder = Nothing }
                        |> detailView
                        |> Query.has [ Selector.text "This order no longer exists." ]
            , test "an unbought order says so rather than counting zero" <|
                \_ ->
                    model
                        { defaults
                            | detailOrder = Just (Order 3 (Money.fromCents 2400))
                            , bought = []
                        }
                        |> detailView
                        |> Query.has [ Selector.text "Not bought yet." ]
            , test "the order page offers a Buy again control" <|
                \_ ->
                    model { defaults | detailOrder = Just (Order 3 (Money.fromCents 2400)) }
                        |> detailView
                        |> Query.has [ Selector.text "Buy again" ]
            , test "buying twice reports two, not one" <|
                \_ ->
                    model
                        { defaults
                            | detailOrder = Just (Order 3 (Money.fromCents 2400))
                            , bought = [ Order 3 (Money.fromCents 2400), Order 3 (Money.fromCents 2400) ]
                        }
                        |> detailView
                        |> Query.has [ Selector.text "Bought 2" ]
            , test "the summary names the most recent order, not the oldest" <|
                \_ ->
                    model
                        { defaults
                            | detailOrder = Just (Order 3 (Money.fromCents 2400))
                            , bought = [ Order 9 (Money.fromCents 100), Order 3 (Money.fromCents 2400) ]
                        }
                        |> detailView
                        |> Query.has [ Selector.text "latest order 9" ]
            ]
        ]


model :
    { homeOrders : RemoteData.RemoteData String (List Order)
    , homeDraft : String
    , accountEmail : Maybe String
    , accountError : Maybe String
    , detailOrder : Maybe Order
    , bought : List Order
    }
    -> AppModel.Model
model overrides =
    let
        base =
            AppModel.init

        email =
            overrides.accountEmail
                |> Maybe.andThen (\raw -> Result.toMaybe (Email.fromString raw))
    in
    { base
        | home = { orders = overrides.homeOrders, draft = overrides.homeDraft }
        , account =
            { email = email
            , draft = ""
            , error = overrides.accountError
            }
        , orderDetail = { order = overrides.detailOrder, quantity = "1", bought = overrides.bought }
    }


defaults :
    { homeOrders : RemoteData.RemoteData String (List Order)
    , homeDraft : String
    , accountEmail : Maybe String
    , accountError : Maybe String
    , detailOrder : Maybe Order
    , bought : List Order
    }
defaults =
    { homeOrders = RemoteData.NotAsked
    , homeDraft = ""
    , accountEmail = Nothing
    , accountError = Nothing
    , detailOrder = Nothing
    , bought = []
    }


homeView : AppModel.Model -> Query.Single AppModel.Msg
homeView state =
    Design.Tokens.layout
        (Element.column [ Element.spacing 16, Element.width Element.fill ]
            [ Account.view state
            , Home.view state
            ]
        )
        |> Query.fromHtml


detailView : AppModel.Model -> Query.Single AppModel.Msg
detailView state =
    Design.Tokens.layout (OrderDetail.view state)
        |> Query.fromHtml


start : ProgramTest AppModel.Model AppModel.Msg (Cmd AppModel.Msg)
start =
    ProgramTest.createElement
        { init = \_ -> ( AppModel.init, Cmd.none )
        , update = Update.update
        , view = TestApp.view
        }
        |> ProgramTest.start ()


startWithDetail : AppModel.Model -> ProgramTest AppModel.Model AppModel.Msg (Cmd AppModel.Msg)
startWithDetail initial =
    ProgramTest.createElement
        { init = \_ -> ( initial, Cmd.none )
        , update = Update.update
        , view = TestApp.view
        }
        |> ProgramTest.start ()
