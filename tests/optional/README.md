# Windows optional dependency consumers

After an everything build with OCCT, OpenQMC and Togl snapshots
present, configure these consumers from the same initialized compiler shell:

```powershell
./bext-cmake.ps1 -S tests/optional -B build/optional-consumers -G Ninja "-DSTAGED_PREFIX=$PWD/build/everything/Release/install"
./bext-cmake.ps1 --build build/optional-consumers
./bext-cmake.ps1 --build build/optional-consumers --target test
```

Use an absolute `STAGED_PREFIX`, keep its `bin` directory on `PATH`, and pass
the same compiler options used for the dependency build. MinGW uses the
MSYS2 UCRT64 shell and `bext-cmake.sh`. OCCT must have been configured with
`OCCT_BUILD_TEST_TOOLKITS=ON`.
To validate individual components, set `BEXT_OPTIONAL_COMPONENTS` to a subset
of `OCCT;OPENQMC;TOGL;KIGUMI;METRIKO;OPENNURBS`. The last three are opt-in.
Use `-DBEXT_OPTIONAL_COMPONENTS=OPENNURBS` after building `OPENNURBS_BLD-install`
to check BREP compaction, survivor order and attached user data ownership.
Use `-DBEXT_OPTIONAL_COMPONENTS=METRIKO` after building `METRIKO_BLD-install`
to remesh a box using the headers in the adjacent `noinstall` prefix.
Use `-DBEXT_OPTIONAL_COMPONENTS=KIGUMI` with the install tree produced by
`KIGUMI_BLD-install` to test a one-sided plate cut with the packaged headers.

The consumers check OCCT solid construction and BRep serialization, OpenQMC
sampling and domain branching, and Togl package loading, OpenGL drawing and
context sharing. Togl requires a working Windows OpenGL implementation.
