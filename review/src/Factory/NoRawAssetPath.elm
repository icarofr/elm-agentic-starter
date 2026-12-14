module Factory.NoRawAssetPath exposing (rule)

{-|

@docs rule

-}

import Elm.Syntax.Expression as Expression exposing (Expression)
import Elm.Syntax.Node as Node exposing (Node)
import Elm.Syntax.Range exposing (Range)
import Review.Rule as Rule exposing (Error, Rule)


rule : Rule
rule =
    Rule.newProjectRuleSchema "Factory.NoRawAssetPath" ()
        |> Rule.withModuleVisitor moduleVisitor
        |> Rule.withModuleContextUsingContextCreator
            { fromProjectToModule = fromProjectToModule
            , fromModuleToProject = fromModuleToProject
            , foldProjectContexts = foldProjectContexts
            }
        |> Rule.fromProjectRuleSchema


type alias Context =
    { moduleName : String }


type alias ProjectContext =
    ()


moduleVisitor :
    Rule.ModuleRuleSchema {} Context
    -> Rule.ModuleRuleSchema { hasAtLeastOneVisitor : () } Context
moduleVisitor schema =
    schema
        |> Rule.withExpressionEnterVisitor expressionVisitor


fromProjectToModule : Rule.ContextCreator ProjectContext Context
fromProjectToModule =
    Rule.initContextCreator
        (\moduleName _ -> { moduleName = String.join "." moduleName })
        |> Rule.withModuleName


fromModuleToProject : Rule.ContextCreator Context ProjectContext
fromModuleToProject =
    Rule.initContextCreator (\_ -> ())


foldProjectContexts : ProjectContext -> ProjectContext -> ProjectContext
foldProjectContexts _ _ =
    ()


assetAttributes : List String
assetAttributes =
    [ "src", "href", "poster", "srcset" ]


isAssetPath : String -> Bool
isAssetPath value =
    let
        afterSlash =
            String.dropLeft 1 value

        lastSegment =
            afterSlash |> String.split "/" |> List.reverse |> List.head |> Maybe.withDefault ""

        hasExtension =
            lastSegment
                |> String.split "."
                |> (\parts -> List.length parts >= 2)
    in
    String.startsWith "/" value
        && String.contains "." afterSlash
        && hasExtension
        && not (String.endsWith "." lastSegment)
        && not (String.contains " " value)


expressionVisitor : Node Expression -> Context -> ( List (Error {}), Context )
expressionVisitor node context =
    case Node.value node of
        Expression.Application (head :: args) ->
            case ( Node.value head, args ) of
                ( Expression.FunctionOrValue _ attrName, [ firstArg ] ) ->
                    if List.member attrName assetAttributes then
                        case Node.value firstArg of
                            Expression.Literal value ->
                                if isAssetPath value then
                                    ( [ error attrName value (Node.range firstArg) ], context )

                                else
                                    ( [], context )

                            _ ->
                                ( [], context )

                    else
                        ( [], context )

                _ ->
                    ( [], context )

        _ ->
            ( [], context )


error : String -> String -> Range -> Error {}
error attrName value range =
    Rule.error
        { message = "Raw asset path `" ++ value ++ "` passed to `" ++ attrName ++ "`."
        , details =
            [ "scripts/verify.janet check 6 only sees asset references spelled as `UrlPath.join`."
            , "A raw string is invisible to it, so a missing file ships as a 404 that only a"
            , "crawler or a user hits."
            , "Build the path with `[ \"images\", \"icon.png\" ] |> UrlPath.join`, which makes"
            , "check 6 resolve it against `public/` on every build."
            ]
        }
        range
