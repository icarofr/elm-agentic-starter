module ReviewConfig exposing (config, requiredRuleIds)

{-|

@docs config, requiredRuleIds

-}

import Factory.ClassesAreLiteral
import Factory.MessageNaming
import Factory.NoChildMessage
import Factory.NoComment
import Factory.NoDeadMessage
import Factory.NoEffectInSlices
import Factory.NoRawAssetPath
import Factory.NoRawLiteralEscape
import Factory.NoRawStyle
import Factory.NoRenderEffect
import Factory.NoRouteState
import Factory.OpaqueDomain
import NoDebug.Log
import NoDebug.TodoOrToString
import NoExposingEverything
import NoImportingEverything
import NoMissingTypeAnnotation
import NoMissingTypeExpose
import NoPrematureLetComputation
import NoUnused.Dependencies
import NoUnused.Exports
import NoUnused.Modules
import NoUnused.Parameters
import NoUnused.Variables
import Review.Rule as Rule exposing (Rule)
import Simplify


ignoredDirectories : List String
ignoredDirectories =
    [ "src/Api"
    , ".elm-pages"
    , "gen"
    , ".elm-tailwind"
    ]


config : List Rule
config =
    List.map
        (Rule.ignoreErrorsForDirectories ignoredDirectories)
        [ NoUnused.Modules.rule
        , NoUnused.Exports.rule
        , NoUnused.Variables.rule
        , NoUnused.Parameters.rule
        , NoUnused.Dependencies.rule
        , NoDebug.Log.rule
        , NoDebug.TodoOrToString.rule
        , NoExposingEverything.rule
        , NoImportingEverything.rule []
        , NoMissingTypeAnnotation.rule
        , NoPrematureLetComputation.rule
        , NoMissingTypeExpose.rule
        , Simplify.rule Simplify.defaults
        , Factory.NoRenderEffect.rule
        , Factory.NoChildMessage.rule
        , Factory.NoRawStyle.rule
        , Factory.ClassesAreLiteral.rule
        , Factory.NoRawLiteralEscape.rule
        , Factory.MessageNaming.rule
        , Factory.NoDeadMessage.rule
        , Factory.NoEffectInSlices.rule
        , Factory.NoRouteState.rule
        , Factory.OpaqueDomain.rule
        , Factory.NoRawAssetPath.rule
        , Factory.NoComment.rule
        ]


requiredRuleIds : List String
requiredRuleIds =
    [ "Factory.NoDeadMessage"
    , "Factory.NoEffectInSlices"
    , "Factory.NoRouteState"
    , "Factory.OpaqueDomain"
    , "Factory.NoRawAssetPath"
    , "Factory.NoRenderEffect"
    , "Factory.NoChildMessage"
    , "Factory.NoRawStyle"
    , "Factory.ClassesAreLiteral"
    , "Factory.NoRawLiteralEscape"
    , "Factory.MessageNaming"
    , "Factory.NoComment"
    ]
