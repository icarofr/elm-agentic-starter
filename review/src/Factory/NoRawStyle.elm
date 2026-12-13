module Factory.NoRawStyle exposing (rule)

{-|

@docs rule

-}

import Elm.Syntax.Expression as Expression exposing (Expression)
import Elm.Syntax.Node as Node exposing (Node)
import Elm.Syntax.Range exposing (Range)
import Review.ModuleNameLookupTable as ModuleNameLookupTable exposing (ModuleNameLookupTable)
import Review.Rule as Rule exposing (Error, Rule)


designTokenModule : String
designTokenModule =
    "Design.Tokens"


banned : List String
banned =
    [ "style", "class", "classList" ]


stylingAttributeNames : List String
stylingAttributeNames =
    [ "style", "class", "classList" ]


launderingFunctions : List ( String, String )
launderingFunctions =
    [ ( "Html.Attributes", "map" ) ]


rule : Rule
rule =
    Rule.newProjectRuleSchema "Factory.NoRawStyle" ()
        |> Rule.withModuleVisitor moduleVisitor
        |> Rule.withModuleContextUsingContextCreator
            { fromProjectToModule = fromProjectToModule
            , fromModuleToProject = fromModuleToProject
            , foldProjectContexts = foldProjectContexts
            }
        |> Rule.fromProjectRuleSchema


moduleVisitor :
    Rule.ModuleRuleSchema {} Context
    -> Rule.ModuleRuleSchema { hasAtLeastOneVisitor : () } Context
moduleVisitor schema =
    schema
        |> Rule.withExpressionEnterVisitor expressionVisitor


type alias Context =
    { lookupTable : ModuleNameLookupTable
    , moduleName : String
    }


type alias ProjectContext =
    ()


fromProjectToModule : Rule.ContextCreator ProjectContext Context
fromProjectToModule =
    Rule.initContextCreator
        (\lookupTable moduleName _ ->
            { lookupTable = lookupTable
            , moduleName = String.join "." moduleName
            }
        )
        |> Rule.withModuleNameLookupTable
        |> Rule.withModuleName


fromModuleToProject : Rule.ContextCreator Context ProjectContext
fromModuleToProject =
    Rule.initContextCreator (\_ -> ())


foldProjectContexts : ProjectContext -> ProjectContext -> ProjectContext
foldProjectContexts _ _ =
    ()


expressionVisitor : Node Expression -> Context -> ( List (Error {}), Context )
expressionVisitor node context =
    if context.moduleName == designTokenModule then
        ( [], context )

    else
        case Node.value node of
            Expression.FunctionOrValue _ name ->
                if List.member name banned && resolvesToHtmlAttributes context node then
                    ( [ bannedAttribute name (Node.range node) ], context )

                else
                    ( [], context )

            Expression.Application (head :: args) ->
                case Node.value head of
                    Expression.FunctionOrValue _ "attribute" ->
                        case args of
                            nameArg :: _ ->
                                case Node.value nameArg of
                                    Expression.Literal literal ->
                                        if
                                            List.member literal stylingAttributeNames
                                                && resolvesToHtmlAttributes context head
                                        then
                                            ( [ genericBannedAttribute literal (Node.range node) ], context )

                                        else
                                            ( [], context )

                                    _ ->
                                        ( [], context )

                            [] ->
                                ( [], context )

                    Expression.FunctionOrValue _ functionName ->
                        if
                            isLaunderingFunction context head functionName
                                && List.any mentionsBannedAttribute args
                        then
                            ( [ launderedAttribute functionName (Node.range node) ], context )

                        else
                            ( [], context )

                    _ ->
                        ( [], context )

            _ ->
                ( [], context )


isLaunderingFunction : Context -> Node Expression -> String -> Bool
isLaunderingFunction context node name =
    List.any
        (\( moduleName, functionName ) ->
            functionName
                == name
                && (ModuleNameLookupTable.moduleNameFor context.lookupTable node
                        |> Maybe.map (String.join ".")
                        |> Maybe.withDefault ""
                        |> (==) moduleName
                   )
        )
        launderingFunctions


mentionsBannedAttribute : Node Expression -> Bool
mentionsBannedAttribute node =
    case Node.value node of
        Expression.FunctionOrValue _ name ->
            List.member name banned

        Expression.Application parts ->
            List.any mentionsBannedAttribute parts

        Expression.ParenthesizedExpression inner ->
            mentionsBannedAttribute inner

        Expression.OperatorApplication _ _ left right ->
            mentionsBannedAttribute left || mentionsBannedAttribute right

        Expression.TupledExpression parts ->
            List.any mentionsBannedAttribute parts

        Expression.ListExpr parts ->
            List.any mentionsBannedAttribute parts

        Expression.RecordExpr fields ->
            List.any (\( _, value ) -> mentionsBannedAttribute value) (List.map Node.value fields)

        _ ->
            False


bannedAttribute : String -> Range -> Error {}
bannedAttribute name range =
    Rule.error
        { message =
            "`Html.Attributes."
                ++ name
                ++ "` is not allowed outside `"
                ++ designTokenModule
                ++ "`."
        , details =
            [ "Styling lives in one place so it is enumerable and reviewable."
            , "Use a typed token exported from `"
                ++ designTokenModule
                ++ "`: every class is a `Tailwind` value there, and a misspelled"
            , "one does not compile (ADR 0006)."
            , "An untyped class or style string is a name the compiler cannot check —"
            , "which is exactly the kind of thing that drifts when generated."
            ]
        }
        range


genericBannedAttribute : String -> Range -> Error {}
genericBannedAttribute literal range =
    Rule.error
        { message =
            "`Html.Attributes.attribute \""
                ++ literal
                ++ "\"` is a banned styling attribute spelled generically."
        , details =
            [ "`attribute \"style\" …` bypasses the `style` check while doing the same thing."
            , "Use a typed token exported from `"
                ++ designTokenModule
                ++ "`."
            ]
        }
        range


launderedAttribute : String -> Range -> Error {}
launderedAttribute functionName range =
    Rule.error
        { message =
            "`Html.Attributes."
                ++ functionName
                ++ "` re-injects a raw `Html.Attribute`, including styling."
        , details =
            [ "It is one way a raw `style`/`class` can be smuggled past the direct checks,"
            , "by building the attribute somewhere the rule does not look."
            , "If you need an attribute no typed token models, add it to `"
                ++ designTokenModule
                ++ "` so the decision is reviewable."
            , "`Design.Tokens` itself is exempt, which is where such a bridge belongs."
            ]
        }
        range


resolvesToHtmlAttributes : Context -> Node Expression -> Bool
resolvesToHtmlAttributes context node =
    ModuleNameLookupTable.moduleNameFor context.lookupTable node
        |> Maybe.map (String.join ".")
        |> Maybe.map (\moduleName -> moduleName == "Html.Attributes")
        |> Maybe.withDefault False
