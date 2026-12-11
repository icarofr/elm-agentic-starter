module Violations.Render exposing
    ( fetchPlayers
    , viewAliasedHttp
    , viewEffectOneCallAway
    , viewLetBoundEffect
    , viewRecordWrapped
    )

import Html exposing (Html)
import Http as H


viewAliasedHttp : Html msg
viewAliasedHttp =
    let
        _ =
            H.get { url = "/x", expect = H.expectString (\_ -> ()) }
    in
    Html.div [] []


viewEffectOneCallAway : Html msg
viewEffectOneCallAway =
    let
        _ =
            fetchPlayers
    in
    Html.div [] []


fetchPlayers : Cmd msg
fetchPlayers =
    H.get { url = "/players", expect = H.expectString (\_ -> ()) }


viewRecordWrapped : { title : String, body : Html msg } -> Html msg
viewRecordWrapped page =
    let
        _ =
            H.get { url = "/y", expect = H.expectString (\_ -> ()) }
    in
    page.body


viewLetBoundEffect : Html msg
viewLetBoundEffect =
    let
        _ =
            H.get { url = "/z", expect = H.expectString (\_ -> ()) }

        unused =
            0
    in
    Html.div [] [ Html.text (String.fromInt unused) ]
