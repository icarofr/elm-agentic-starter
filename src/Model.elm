module Model exposing
    ( Model, Msg(..), init
    , AccountModel, HomeModel, OrderDetailModel
    )

{-|

@docs Model, Msg, init

-}

import Domain.Email exposing (Email)
import Domain.Order exposing (Order)
import Shared.RemoteData as RemoteData exposing (RemoteData)


type alias Model =
    { home : HomeModel
    , account : AccountModel
    , orderDetail : OrderDetailModel
    }


type alias HomeModel =
    { orders : RemoteData String (List Order)
    , draft : String
    }


type alias OrderDetailModel =
    { order : Maybe Order
    , quantity : String
    , bought : List Order
    }


type alias AccountModel =
    { email : Maybe Email
    , draft : String
    , error : Maybe String
    }


type Msg
    = ClickedReloadOrders
    | SucceededLoadOrders (List Order)
    | FailedLoadOrders String
    | UpdatedDraft String
    | UpdatedEmailDraft String
    | ClickedSaveAccount
    | SucceededSaveAccount Email
    | FailedSaveAccount String
    | ClickedSignOut
    | UpdatedQuantity String
    | ClickedBuyAgain


init : Model
init =
    { home = { orders = RemoteData.NotAsked, draft = "" }
    , account = { email = Nothing, draft = "", error = Nothing }
    , orderDetail = { order = Nothing, quantity = "1", bought = [] }
    }
