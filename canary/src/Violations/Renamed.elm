module Violations.Renamed exposing (Msg(..), view)

import AllowKid
import Html exposing (Html)


type Msg
    = Kid AllowKid.Action
    | ClickedRefresh


view : Html Msg
view =
    Html.map Kid AllowKid.view
