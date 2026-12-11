module Factory.NoComment exposing (rule)

{-|

@docs rule

-}

import Elm.Syntax.Node as Node exposing (Node)
import Review.Rule as Rule exposing (Rule)


allowlist : List String
allowlist =
    []


type alias Context =
    { path : String }


rule : Rule
rule =
    Rule.newProjectRuleSchema "Factory.NoComment" ()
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
        |> Rule.withCommentsVisitor commentsVisitor


commentsVisitor : List (Node String) -> Context -> ( List (Rule.Error {}), Context )
commentsVisitor comments context =
    if List.member context.path allowlist then
        ( [], context )

    else
        ( List.filterMap reportableComment comments, context )


reportableComment : Node String -> Maybe (Rule.Error {})
reportableComment node =
    if isDocsBlock (Node.value node) then
        Nothing

    else
        Just
            (Rule.error
                { message = "Comments are not kept. A decision belongs in an ADR."
                , details =
                    [ "Delete it if the code already says it, or record the decision in docs/adr/ and link it with `see ADR NNNN`."
                    , "A file that still has comments goes on `allowlist` in this module; it is empty because every comment has been dealt with."
                    ]
                }
                (Node.range node)
            )


isDocsBlock : String -> Bool
isDocsBlock trimmed =
    String.contains "@docs" trimmed


fromProjectToModule : Rule.ContextCreator () Context
fromProjectToModule =
    Rule.initContextCreator (\path _ -> { path = path })
        |> Rule.withFilePath


fromModuleToProject : Rule.ContextCreator Context ()
fromModuleToProject =
    Rule.initContextCreator (\_ -> ())


foldProjectContexts : () -> () -> ()
foldProjectContexts _ _ =
    ()
