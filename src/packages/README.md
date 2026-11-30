# Packages

Third-party libraries, copied in unchanged so the game builds without a package manager.

| Folder | What | Version | Licence |
|---|---|---|---|
| `Vide` | centau/vide: reactive UI | 0.4.1 | MIT (`LICENSE-vide.md`) |
| `RippleCore` | littensy/ripple: springs and tweens | 0.10.2 | MIT (`LICENSE-ripple.md`) |
| `VideRipple/src` | littensy/vide-ripple: Ripple hooks for Vide | 0.10.2 | MIT |

`Ripple.luau` and the two files beside `VideRipple/src` are ours: they point the
libraries at each other. To update a library, replace its folder from the tagged source.
