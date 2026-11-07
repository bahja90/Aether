# Wallpaper categories

The approved 0.43 test publish uses **14 browsing destinations (13 main categories plus Unspecified)**. It retains the 25 **Genre** labels exposed by the [Wallpaper Engine Steam Workshop](https://steamcommunity.com/workshop/browse/?appid=431960) in the reference snapshot checked on 2026-11-07 as compatible underlying metadata. This replaces the earlier plan to show all 25 as separate sidebar rows.

| Browsing destination | Included source genres |
| --- | --- |
| Art & Design | Abstract, CGI, Pixel art, Retro |
| Animals | Animal |
| Anime & Animation | Anime, Cartoon |
| Characters | Girls, Guys, MMD |
| Fantasy | Fantasy, Medieval |
| Gaming | Game |
| Humor | Memes |
| Movies & TV | Television |
| Music | Music |
| Nature | Nature, Landscape, Relaxing |
| Sci-Fi & Technology | Sci-Fi, Cyberpunk, Technology |
| Sports | Sports |
| Vehicles | Vehicle |
| Unspecified | Unspecified |

The sidebar and imported-wallpaper category picker show only the browsing destinations above. A destination includes all its child genres. Static/Animated remains an independent filter. No placeholder artwork is added to populate empty categories.

Saved imports and publisher packs keep their granular genre labels: a Pixel art item still encodes as Pixel art, not Abstract, until explicitly recategorized by the user. Search matches the original genre, legacy aliases and the broader browsing title. Grouping does not infer exact tags for an item assigned only to a broad category. Merged groups can still include diverse artwork; they are navigation defaults, not claims that every child style is interchangeable.

## Compatibility

| Previous saved label | Canonical label |
| --- | --- |
| Gaming | Game |
| Other | Unspecified |
| Space | Sci-Fi |
| Minimal | Abstract |

Older library and publisher-pack JSON is decoded through this mapping. New saves use canonical labels, while the previous labels remain search aliases. Wallpaper IDs, source files and display assignments are unchanged. Unknown future category strings fall back to Unspecified rather than invalidating the whole saved library.

Space and Minimal are no longer separate categories. MMD and CGI are source classification labels only: Aether still supports its documented image/video imports and experimental procedural Metal layers, not arbitrary MMD projects or third-party 3D scene formats. The Movies & TV destination also accepts user-classified movie artwork, using the canonical Television value when newly assigned in the UI.
