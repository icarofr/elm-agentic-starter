module Factory.NoRawLiteralEscape exposing (rule)

{-| One rule for the two escape-hatch defects that a text matcher cannot see.


## What this replaces, and why

The gate used to hold two Python checks: a location-and-count check inside
`verify.sh`, and `scripts/check-raw-literals.py` for repetition. Both matched the
_spelling_ `Tw.raw` with a regular expression. That is a claim about text, and the
compiler's job is names, so it was always defeatable:

    import Tailwind as Tw exposing (Tailwind, raw)   -- now `raw` is in scope
    import Tailwind as T exposing (raw)

    Tw.classes [ raw "max-w-2xl" ]        -- no `Tw.` to match
    Tw.classes [ T.raw "max-w-2xl" ]      -- an alias defeats any regex

Measured on the version this rule replaced: a module importing `raw` unqualified,
or through an alias, spelled the same literal twice and the matcher printed
`OK 0 Tw.raw literal(s)`. Nothing else noticed, because the class still extracts,
so the stylesheet is byte-identical and checks 11b and 11d stay green.

A name lookup table does not have that hole. `ModuleNameLookupTable.moduleNameFor`
resolves `raw`, `T.raw`, and a locally shadowed `raw` to the module that actually
defines it, so the rule sees every spelling the compiler sees. That is the whole
argument of ADR 0024: a check written in the grammar of its input cannot prove a
claim about resolution.


## The two defects, one pass

1.  **Location.** `raw` may be called only from `src/Design/Tokens.elm`, and at
    most `budget` times. Anywhere else it is an untyped class far from the design
    vocabulary, which is the thing `Factory.NoRawStyle` exists to forbid.
2.  **Repetition.** Each literal may be spelled exactly once, _anywhere_, the
    token module included. A literal written twice is a token that was never
    named: the day the design moves, an edit fixes one copy and leaves the rest.

They are independent in both directions, which is why both live here rather than
one standing in for the other: a location check passes a token module repeating
one literal six times, and a repetition check passes a page writing one raw class
inline.

@docs rule

-}

import Dict exposing (Dict)
import Elm.Syntax.Expression as Expression exposing (Expression)
import Elm.Syntax.ModuleName exposing (ModuleName)
import Elm.Syntax.Node as Node exposing (Node)
import Elm.Syntax.Range exposing (Range)
import Review.ModuleNameLookupTable as ModuleNameLookupTable exposing (ModuleNameLookupTable)
import Review.Rule as Rule exposing (Error, Rule)


sanctionedModule : ModuleName
sanctionedModule =
    [ "Design", "Tokens" ]


budget : Int
budget =
    2


rule : Rule
rule =
    Rule.newProjectRuleSchema "Factory.NoRawLiteralEscape" initialProjectContext
        |> Rule.withModuleVisitor moduleVisitor
        |> Rule.withModuleContextUsingContextCreator
            { fromProjectToModule = fromProjectToModule
            , fromModuleToProject = fromModuleToProject
            , foldProjectContexts = foldProjectContexts
            }
        |> Rule.withFinalProjectEvaluation finalEvaluation
        |> Rule.fromProjectRuleSchema


type alias Occurrence =
    { literal : String
    , moduleName : ModuleName
    , key : Rule.ModuleKey
    , range : Range
    }


type alias ProjectContext =
    { occurrences : List Occurrence }


type alias ModuleContext =
    { lookupTable : ModuleNameLookupTable
    , moduleName : ModuleName
    , key : Rule.ModuleKey
    , literals : List ( String, Range )
    }


initialProjectContext : ProjectContext
initialProjectContext =
    { occurrences = [] }


moduleVisitor :
    Rule.ModuleRuleSchema {} ModuleContext
    -> Rule.ModuleRuleSchema { hasAtLeastOneVisitor : () } ModuleContext
moduleVisitor schema =
    schema
        |> Rule.withExpressionEnterVisitor expressionVisitor


fromProjectToModule : Rule.ContextCreator ProjectContext ModuleContext
fromProjectToModule =
    Rule.initContextCreator
        (\lookupTable moduleName moduleKey _ ->
            { lookupTable = lookupTable
            , moduleName = moduleName
            , key = moduleKey
            , literals = []
            }
        )
        |> Rule.withModuleNameLookupTable
        |> Rule.withModuleName
        |> Rule.withModuleKey


fromModuleToProject : Rule.ContextCreator ModuleContext ProjectContext
fromModuleToProject =
    Rule.initContextCreator
        (\moduleContext ->
            { occurrences =
                List.map
                    (\( literal, range ) ->
                        { literal = literal
                        , moduleName = moduleContext.moduleName
                        , key = moduleContext.key
                        , range = range
                        }
                    )
                    (List.reverse moduleContext.literals)
            }
        )


foldProjectContexts : ProjectContext -> ProjectContext -> ProjectContext
foldProjectContexts a b =
    { occurrences = a.occurrences ++ b.occurrences }


expressionVisitor : Node Expression -> ModuleContext -> ( List (Error {}), ModuleContext )
expressionVisitor node context =
    case Node.value node of
        Expression.Application (head :: args) ->
            case ( Node.value head, args ) of
                ( Expression.FunctionOrValue _ "raw", [ arg ] ) ->
                    if resolvesToTailwind context head then
                        case Node.value arg of
                            Expression.Literal literal ->
                                ( locationErrors context node
                                , { context | literals = ( literal, Node.range arg ) :: context.literals }
                                )

                            _ ->
                                ( [], context )

                    else
                        ( [], context )

                _ ->
                    ( [], context )

        _ ->
            ( [], context )


resolvesToTailwind : ModuleContext -> Node Expression -> Bool
resolvesToTailwind context node =
    ModuleNameLookupTable.moduleNameFor context.lookupTable node
        == Just [ "Tailwind" ]


locationErrors : ModuleContext -> Node Expression -> List (Error {})
locationErrors context node =
    if context.moduleName == sanctionedModule then
        []

    else
        [ Rule.error
            { message = "`raw` is the escape hatch, and it belongs in `Design.Tokens`."
            , details =
                [ "A raw class anywhere else is an untyped style string far from the design"
                , "vocabulary — the thing `Factory.NoRawStyle` exists to forbid, reached"
                , "through the one hatch it cannot see."
                , ""
                , "Fix: add a named token to `Design.Tokens` and use the token here."
                ]
            }
            (Node.range node)
        ]


finalEvaluation : ProjectContext -> List (Error { useErrorForModule : () })
finalEvaluation context =
    let
        repeatedErrors =
            Dict.foldr repeated [] (groupByLiteral context.occurrences)

        budgetErrors =
            if List.length context.occurrences > budget then
                case List.head context.occurrences of
                    Just first ->
                        [ Rule.errorForModule first.key
                            { message =
                                "`raw` is used "
                                    ++ String.fromInt (List.length context.occurrences)
                                    ++ " times in "
                                    ++ String.join "." first.moduleName
                                    ++ ", over the budget of "
                                    ++ String.fromInt budget
                            , details =
                                [ "The hatch is real — the generator cannot name every utility — but it is"
                                , "meant to stay countable. A rising count is a design that is being spelled"
                                , "by hand instead of named."
                                , ""
                                , "Fix: name the class in `Design.Tokens`, or raise `budget` in"
                                , "`Factory.NoRawLiteralEscape` deliberately."
                                ]
                            }
                            first.range
                        ]

                    Nothing ->
                        []

            else
                []
    in
    repeatedErrors ++ budgetErrors


groupByLiteral : List Occurrence -> Dict String (List Occurrence)
groupByLiteral occurrences =
    List.foldl
        (\occurrence ->
            Dict.update occurrence.literal
                (\existing -> Just (occurrence :: Maybe.withDefault [] existing))
        )
        Dict.empty
        occurrences


repeated : String -> List Occurrence -> List (Error { useErrorForModule : () }) -> List (Error { useErrorForModule : () })
repeated literal occurrences collected =
    case List.reverse occurrences of
        [] ->
            collected

        [ _ ] ->
            collected

        first :: rest ->
            Rule.errorForModule first.key
                { message =
                    "`raw \""
                        ++ literal
                        ++ "\"` is spelled "
                        ++ String.fromInt (List.length occurrences)
                        ++ " times"
                , details =
                    [ "Repetition is a token that was never named: the day the design moves, an edit"
                    , "fixes one copy and leaves the rest."
                    , ""
                    , "Fix: name the class once in `Design.Tokens` and use the name."
                    , ""
                    , "Other spellings: "
                        ++ String.join ", "
                            (List.map
                                (\occurrence ->
                                    String.join "." occurrence.moduleName
                                        ++ " line "
                                        ++ String.fromInt occurrence.range.start.row
                                )
                                rest
                            )
                    ]
                }
                first.range
                :: collected
