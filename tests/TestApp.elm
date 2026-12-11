module TestApp exposing (main, view)

import Browser
import Design.Tokens
import Element
import Html exposing (Html)
import Model as AppModel
import Page.Account as Account
import Page.Home as Home
import Page.OrderDetail as OrderDetail
import Update


main : Program () AppModel.Model AppModel.Msg
main =
    Browser.element
        { init = \_ -> ( AppModel.init, Cmd.none )
        , update = Update.update
        , view = view
        , subscriptions = \_ -> Sub.none
        }


view : AppModel.Model -> Html AppModel.Msg
view model =
    Design.Tokens.layout
        (Element.column [ Element.spacing 16, Element.width Element.fill ]
            [ Account.view model
            , Home.view model
            , OrderDetail.view model
            ]
        )
