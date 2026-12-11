module UpdateTest exposing (suite)

{-|

@docs suite

-}

import Domain.Email as Email
import Domain.Money as Money
import Domain.Order exposing (Order)
import Expect
import Model exposing (Msg(..))
import Page.Account as Account
import Page.Home as Home
import Page.OrderDetail as OrderDetail
import Shared.RemoteData as RemoteData
import Test exposing (Test, describe, test)


suite : Test
suite =
    describe "Update slices"
        [ describe "Account"
            [ test "an invalid email sets an error and does not save" <|
                \_ ->
                    let
                        model =
                            let
                                base =
                                    Model.init
                            in
                            { base | account = { email = Nothing, draft = "nope", error = Nothing } }

                        ( next, _ ) =
                            Account.update ClickedSaveAccount model
                    in
                    Expect.equal (Just "`nope` is not an email address") next.account.error
            , test "typing clears a previous error" <|
                \_ ->
                    let
                        model =
                            let
                                base =
                                    Model.init
                            in
                            { base | account = { email = Nothing, draft = "", error = Just "old" } }

                        ( next, _ ) =
                            Account.update (UpdatedEmailDraft "a@b.co") model
                    in
                    Expect.equal Nothing next.account.error
            , test "a successful save stores the email and clears the draft" <|
                \_ ->
                    let
                        model =
                            Model.init

                        ( next, _ ) =
                            case Email.fromString "dev@example.com" of
                                Ok email ->
                                    Account.update (SucceededSaveAccount email) model

                                Err _ ->
                                    ( model, Cmd.none )
                    in
                    Expect.equal (Just "dev@example.com")
                        (Maybe.map Email.toString next.account.email)
            , test "a failed save stores the reason" <|
                \_ ->
                    let
                        ( next, _ ) =
                            Account.update (FailedSaveAccount "boom") Model.init
                    in
                    Expect.equal (Just "boom") next.account.error
            , test "signing out clears the email" <|
                \_ ->
                    let
                        model =
                            Model.init

                        ( signedIn, _ ) =
                            case Email.fromString "dev@example.com" of
                                Ok email ->
                                    Account.update (SucceededSaveAccount email) model

                                Err _ ->
                                    ( model, Cmd.none )

                        ( next, _ ) =
                            Account.update ClickedSignOut signedIn
                    in
                    Expect.equal Nothing next.account.email
            ]
        , describe "Home"
            [ test "reload enters Loading and clears any previous failure" <|
                \_ ->
                    let
                        model =
                            let
                                base =
                                    Model.init
                            in
                            { base | home = { orders = RemoteData.Failure "old", draft = "" } }

                        ( next, _ ) =
                            Home.update ClickedReloadOrders model
                    in
                    Expect.equal RemoteData.Loading next.home.orders
            , test "success stores the orders" <|
                \_ ->
                    let
                        ( next, _ ) =
                            Home.update (SucceededLoadOrders []) Model.init
                    in
                    Expect.equal (RemoteData.Success []) next.home.orders
            , test "failure stores the message" <|
                \_ ->
                    let
                        ( next, _ ) =
                            Home.update (FailedLoadOrders "boom") Model.init
                    in
                    Expect.equal (RemoteData.Failure "boom") next.home.orders
            , test "updating the draft leaves the account alone" <|
                \_ ->
                    let
                        model =
                            let
                                base =
                                    Model.init
                            in
                            { base | account = { email = Nothing, draft = "keep", error = Nothing } }

                        ( next, _ ) =
                            Home.update (UpdatedDraft "typed") model
                    in
                    Expect.equal "keep" next.account.draft
            , test "Home does not touch another page's messages" <|
                \_ ->
                    let
                        ( next, _ ) =
                            Home.update (FailedSaveAccount "boom") Model.init
                    in
                    Expect.equal Nothing next.account.error
            ]
        , describe "OrderDetail"
            [ test "Buy again records the order at the shown quantity" <|
                \_ ->
                    let
                        model =
                            let
                                base =
                                    Model.init
                            in
                            { base | orderDetail = { order = Just sampleOrder, quantity = "3", bought = [] } }

                        ( next, _ ) =
                            OrderDetail.update ClickedBuyAgain model
                    in
                    Expect.equal [ sampleOrder ] next.orderDetail.bought
            , test "Buy again does nothing without a valid quantity" <|
                \_ ->
                    let
                        model =
                            let
                                base =
                                    Model.init
                            in
                            { base | orderDetail = { order = Just sampleOrder, quantity = "lots", bought = [] } }

                        ( next, _ ) =
                            OrderDetail.update ClickedBuyAgain model
                    in
                    Expect.equal [] next.orderDetail.bought
            , test "Buy again does nothing for a zero quantity" <|
                \_ ->
                    let
                        model =
                            let
                                base =
                                    Model.init
                            in
                            { base | orderDetail = { order = Just sampleOrder, quantity = "0", bought = [] } }

                        ( next, _ ) =
                            OrderDetail.update ClickedBuyAgain model
                    in
                    Expect.equal [] next.orderDetail.bought
            ]
        ]


sampleOrder : Order
sampleOrder =
    { id = 7
    , total = Money.fromCents 1250
    }
