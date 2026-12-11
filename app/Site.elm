module Site exposing (config)

{-|

@docs config, canonicalUrl

-}

import BackendTask exposing (BackendTask)
import FatalError exposing (FatalError)
import Head
import SiteConfig exposing (SiteConfig)


config : SiteConfig
config =
    { canonicalUrl = canonicalUrl
    , head = head
    }


canonicalUrl : String
canonicalUrl =
    "https://factory-starter.invalid"


head : BackendTask FatalError (List Head.Tag)
head =
    BackendTask.succeed
        [ Head.metaName "viewport" (Head.raw "width=device-width,initial-scale=1")
        , Head.sitemapLink "/sitemap.xml"
        ]
