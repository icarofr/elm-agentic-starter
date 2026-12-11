module Factory.NoEffectInSlices exposing (rule)

{-|

@docs rule

-}

import Elm.Syntax.Import exposing (Import)
import Elm.Syntax.Node as Node exposing (Node)
import Review.Rule as Rule exposing (Error, Rule)


adapterModule : String
adapterModule =
    "Effect"


allowedManagers : List String
allowedManagers =
    [ "Shared"
    , "ErrorPage"
    , "Route.Index"
    , "Api"
    ]


rule : Rule
rule =
    Rule.newProjectRuleSchema "Factory.NoEffectInSlices" ()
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
        |> Rule.withImportVisitor importVisitor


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


importVisitor : Node Import -> Context -> ( List (Error {}), Context )
importVisitor node context =
    let
        imported =
            (Node.value node).moduleName
                |> Node.value
                |> String.join "."

        isAppModule =
            startsWithAny [ "Shared", "ErrorPage", "Route.", "Api", "Effect" ] context.moduleName

        allowed =
            List.member context.moduleName allowedManagers || isAppModule
    in
    if imported == adapterModule && not allowed then
        ( [ Rule.error
                { message =
                    "`"
                        ++ context.moduleName
                        ++ "` imports `Effect`, making it a second effect channel."
                , details =
                    [ "Effects in this codebase have one representation: `Cmd Msg`, produced in `update`."
                    , "`Effect` is the elm-pages framework adapter, confined to `app/`."
                    , "Return `Cmd Msg` from this module and let the route adapt it at the boundary."
                    , "The starter's `Effect` had domain constructors, but `fromCmd` accepted any `Cmd`,"
                    , "so it was a manifest rather than a limit — every handler then had to decide"
                    , "which representation an effect was in, and the two drifted."
                    ]
                }
                (Node.range node)
          ]
        , context
        )

    else
        ( [], context )


startsWithAny : List String -> String -> Bool
startsWithAny prefixes name =
    List.any (\prefix -> String.startsWith prefix name) prefixes
