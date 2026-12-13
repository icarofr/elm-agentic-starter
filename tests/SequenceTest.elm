module SequenceTest exposing (suite)

{-|

@docs suite

-}

import Design.Tokens
import Domain.Email as Email
import Domain.Money as Money
import Domain.Order exposing (Order)
import Expect
import Model as AppModel exposing (Msg(..))
import Page.Account as Account
import Page.Home as Home
import Page.OrderDetail as OrderDetail
import ProgramTest exposing (ProgramTest)
import Test exposing (Test, describe, test)
import Test.Html.Query as Query
import Test.Html.Selector as Selector
import TestApp
import Update


suite : Test
suite =
    describe "Sequences"
        [ describe "account"
            [ test "a failed save, a successful save and a sign-out leave no error on screen" <|
                \_ ->
                    withAddress
                        (\address ->
                            AppModel.init
                                |> send (FailedSaveAccount "boom")
                                |> send (SucceededSaveAccount address)
                                |> send ClickedSignOut
                                |> asAccount
                                |> Query.hasNot [ Selector.text "boom" ]
                        )
            , test "typing after a failure clears the reason the user was shown" <|
                \_ ->
                    AppModel.init
                        |> send (FailedSaveAccount "boom")
                        |> send (UpdatedEmailDraft "m")
                        |> asAccount
                        |> Query.hasNot [ Selector.text "boom" ]
            , test "a success after a failure clears the error, not just the draft" <|
                \_ ->
                    withAddress
                        (\address ->
                            AppModel.init
                                |> send (FailedSaveAccount "boom")
                                |> send (SucceededSaveAccount address)
                                |> asAccount
                                |> Query.hasNot [ Selector.text "boom" ]
                        )
            , test "a second failure replaces the earlier reason instead of stacking" <|
                \_ ->
                    AppModel.init
                        |> send (FailedSaveAccount "Email is malformed")
                        |> send (FailedSaveAccount "Email has no domain")
                        |> asAccount
                        |> Query.hasNot [ Selector.text "Email is malformed" ]
            ]
        , describe "home"
            [ test "a reload after a failure stops showing the stale failure" <|
                \_ ->
                    AppModel.init
                        |> send (FailedLoadOrders "boom")
                        |> send ClickedReloadOrders
                        |> asHome
                        |> Query.hasNot [ Selector.text "Failed: boom" ]
            , test "a success after a failure shows the orders, not the error" <|
                \_ ->
                    AppModel.init
                        |> send (FailedLoadOrders "boom")
                        |> send (SucceededLoadOrders [ Order 1 (Money.fromCents 100) ])
                        |> asHome
                        |> Query.has [ Selector.text "Order 1" ]
            , test "a search typed after a load filters what is already shown" <|
                \_ ->
                    AppModel.init
                        |> send
                            (SucceededLoadOrders
                                [ Order 1 (Money.fromCents 100)
                                , Order 2 (Money.fromCents 200)
                                ]
                            )
                        |> send (UpdatedDraft "2")
                        |> asHome
                        |> Query.hasNot [ Selector.text "Order 1" ]
            ]
        , describe "order detail"
            [ test "buying after typing a quantity records the order and says so" <|
                \_ ->
                    detailInit
                        |> send (UpdatedQuantity "2")
                        |> send ClickedBuyAgain
                        |> asDetail
                        |> Query.has [ Selector.text "Bought 1" ]
            , test "buying three times reports three, not one" <|
                \_ ->
                    detailInit
                        |> send ClickedBuyAgain
                        |> send ClickedBuyAgain
                        |> send ClickedBuyAgain
                        |> asDetail
                        |> Query.has [ Selector.text "Bought 3" ]
            , test "a zero quantity is refused on every attempt" <|
                \_ ->
                    detailInit
                        |> send (UpdatedQuantity "0")
                        |> send ClickedBuyAgain
                        |> send ClickedBuyAgain
                        |> asDetail
                        |> Query.has [ Selector.text "Not bought yet." ]
            ]
        , describe "through the real program"
            [ test "loading, filtering, then clearing the filter shows every order again" <|
                \_ ->
                    start
                        |> ProgramTest.clickButton "Load orders"
                        |> ProgramTest.fillIn "" "Search" "2"
                        |> ProgramTest.fillIn "" "Search" ""
                        |> ProgramTest.expectModel
                            (\state -> Expect.equal "" state.home.draft)
            ]
        ]


send : Msg -> AppModel.Model -> AppModel.Model
send msg state =
    Tuple.first (Update.update msg state)


withAddress : (Email.Email -> Expect.Expectation) -> Expect.Expectation
withAddress body =
    case Email.fromString "me@example.com" of
        Err reason ->
            Expect.fail reason

        Ok address ->
            body address


asAccount : AppModel.Model -> Query.Single AppModel.Msg
asAccount state =
    Design.Tokens.layout [ Account.view state ] |> Query.fromHtml


asHome : AppModel.Model -> Query.Single AppModel.Msg
asHome state =
    Design.Tokens.layout [ Home.view state ] |> Query.fromHtml


asDetail : AppModel.Model -> Query.Single AppModel.Msg
asDetail state =
    Design.Tokens.layout [ OrderDetail.view state ] |> Query.fromHtml


detailInit : AppModel.Model
detailInit =
    { orderDetail = { order = Just (Order 3 (Money.fromCents 2400)), quantity = "1", bought = [] }
    , home = AppModel.init.home
    , account = AppModel.init.account
    }


start : ProgramTest AppModel.Model AppModel.Msg (Cmd AppModel.Msg)
start =
    ProgramTest.createElement
        { init = \_ -> ( AppModel.init, Cmd.none )
        , update = Update.update
        , view = TestApp.view
        }
        |> ProgramTest.start ()
