module Update exposing (update)

{-|

@docs update

-}

import Model exposing (Model, Msg(..))
import Page.Account as Account
import Page.Home as Home
import Page.OrderDetail as OrderDetail


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        ClickedReloadOrders ->
            Home.update msg model

        SucceededLoadOrders _ ->
            Home.update msg model

        FailedLoadOrders _ ->
            Home.update msg model

        UpdatedDraft _ ->
            Home.update msg model

        UpdatedEmailDraft _ ->
            Account.update msg model

        ClickedSaveAccount ->
            Account.update msg model

        SucceededSaveAccount _ ->
            Account.update msg model

        FailedSaveAccount _ ->
            Account.update msg model

        ClickedSignOut ->
            Account.update msg model

        UpdatedQuantity _ ->
            OrderDetail.update msg model

        ClickedBuyAgain ->
            OrderDetail.update msg model
