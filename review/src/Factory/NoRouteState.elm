module Factory.NoRouteState exposing (rule)

{-|

@docs rule

-}

import Elm.Syntax.Declaration as Declaration exposing (Declaration)
import Elm.Syntax.Node as Node exposing (Node)
import Review.Rule as Rule exposing (Error, Rule)


rule : Rule
rule =
    Rule.newProjectRuleSchema "Factory.NoRouteState" ()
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
        |> Rule.withDeclarationEnterVisitor declarationVisitor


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


isRouteModule : String -> Bool
isRouteModule name =
    String.startsWith "Route." name || name == "Shared"


declarationVisitor : Node Declaration -> Context -> ( List (Error {}), Context )
declarationVisitor node context =
    case Node.value node of
        Declaration.CustomTypeDeclaration custom ->
            let
                name =
                    Node.value custom.name
            in
            if
                isRouteModule context.moduleName
                    && (name == "Msg" || name == "Model" || String.endsWith "Msg" name)
            then
                ( [ Rule.error
                        { message =
                            "`"
                                ++ context.moduleName
                                ++ "` declares its own `"
                                ++ name
                                ++ "` instead of aliasing the app's."
                        , details =
                            [ "A route with its own `Msg` is a component boundary: it can hold state"
                            , "nothing else can see, and its `update` becomes a second state machine."
                            , "The sanctioned spelling is `type alias Msg = AppModel.Msg` — an alias adds"
                            , "no constructors, so the program keeps exactly one `Msg` type."
                            , "Pages under `src/Page/` are slices with no `Msg` of their own at all."
                            ]
                        }
                        (Node.range custom.name)
                  ]
                , context
                )

            else
                ( [], context )

        _ ->
            ( [], context )
