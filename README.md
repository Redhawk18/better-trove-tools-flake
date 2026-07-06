# Better Trove Tools — Nix packaging

Everything needed to build [Better Trove Tools](https://github.com/AallynReed/BetterTroveTools)
on Linux and drop it into your own NixOS / home-manager config.

## Layout

```
flake.nix                                  # overlay + package outputs, for local `nix build`
pkgs/
  better-trove-tools/package.nix           # the app (stages source tree + wrapped launcher)
  python-modules/
    eel/package.nix                        # not in nixpkgs
    bottle-websocket/package.nix           # not in nixpkgs  (dep of eel)
    gevent-websocket/package.nix           # not in nixpkgs  (dep of bottle-websocket)
    binary-reader/package.nix              # not in nixpkgs
```

The four Python modules are the deps nixpkgs doesn't ship. Everything else the
app needs (aiofiles, aiohttp, bottle, gevent, pydantic, pywebview, requests,
toml, vdf, pygobject3, tkinter) is already in `python3Packages`.

## Hashes

All four dependency hashes are **real and filled in** (flat `fetchPypi` SRIs).
The only placeholder is the app's own source in
`pkgs/better-trove-tools/package.nix` — it's a GitHub NAR hash, so generate it
with:

```
nix run nixpkgs#nurl -- https://github.com/AallynReed/BetterTroveTools 2026.07.03
```

and paste the result over that `src` block. (If `nurl` still errors on the
tarball cache, `rm -rf ~/.cache/nix/tarball-cache-v2` first.)

## Build & test standalone

```
nix build .#better-trove-tools
./result/bin/better-trove-tools
# or test a single dep: nix build .#eel
```

## Use it in your own config

Copy `pkgs/` into your config repo, then add the overlay so the new Python
modules resolve, and pull the app into your packages. The overlay is the
important part — it's what makes `python3Packages.eel` etc. exist:

```nix
# in your flake's nixpkgs instantiation
nixpkgs.overlays = [
  (final: prev: {
    pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
      (pyfinal: pyprev: {
        gevent-websocket = pyfinal.callPackage ./pkgs/python-modules/gevent-websocket/package.nix { };
        bottle-websocket = pyfinal.callPackage ./pkgs/python-modules/bottle-websocket/package.nix { };
        eel              = pyfinal.callPackage ./pkgs/python-modules/eel/package.nix { };
        binary-reader    = pyfinal.callPackage ./pkgs/python-modules/binary-reader/package.nix { };
      })
    ];
  })
];

# then, in a NixOS module or home-manager:
environment.systemPackages = [
  (pkgs.callPackage ./pkgs/better-trove-tools/package.nix { })
];
# home-manager equivalent: home.packages = [ ... ];
```

Alternatively, reference this directory as a flake input and use
`inputs.better-trove-tools.packages.${system}.better-trove-tools` directly —
but then remember to also apply the overlay if anything else in your config
wants these Python modules.

## Notes / things worth knowing

- **`gevent-websocket` is old (0.10.1, 2017)** but imports cleanly on modern
  Python for the code paths `bottle-websocket` actually uses — no patch needed.
  If a future Python bump breaks it, the fix is almost always a one-line
  `collections` / `collections.abc` `substituteInPlace`.
- **WebView backend:** the app uses pywebview. With the GTK/WebKit inputs wired
  in `package.nix` it opens a native window; if the typelib path doesn't reach
  the wrapper it silently falls back to the default browser. Both work.
- **Self-updater / community fetches** run at runtime, not build time, so the
  build stays pure and offline. The updater is a no-op on Linux anyway.
- Pinned to tag `2026.07.03`. If you bump it, only the app's `src` hash changes;
  re-run the `nurl` command above.
```
