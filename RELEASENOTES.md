## 1.9.1

fix: keep a hoisted amalgamation behind its own dependencies

* `craftorder` used to hoist an amalgamation in front of a dependent that declared one of its shadowed constituents without checking that the amalgamation's own dependencies had been emitted yet, so the amalgamation could be crafted before them (e.g. `MulleWebFoundation` before `expat`, which made the `expat` library unavailable to the amalgamation's builds)
* when the amalgamation's dependencies are still behind it in the walk order, the amalgamation is now moved forward *together with* them, so a hoisted amalgamation is never built before its own dependencies
* the "can the amalgamation move forward" test used to return success for unmet dependencies (its caller tested the exit status, not ``RVAL``), which made the fallback unreachable; it now reports each dependency that is still missing
* added a craftorder regression case for an amalgamation that depends on a node the walk only reaches through the amalgamation
* test fixes for the strict UUID validation from 1.9.0: ``02-nodelines``, ``03-db`` and ``07-printformatted`` used placeholder UUIDs that are no longer accepted

## 1.9.0

feature: reject malformed UUIDs in node lines

* `sourcetree::nodeline::parse` now validates that a node's UUID is the strict 8-4-4-4-12 hex-digit form and fails with a clear message otherwise, including the offending node line, its character count and the config file it came from
* the error explains that a malformed UUID makes the node invisible to `sync` and `status`, and points at `mulle-sourcetree reuuid`
* repair commands (`reuuid`, `doctor --fix-uuid`) can still read broken configs by setting ``MULLE_SOURCETREE_ALLOW_MALFORMED_UUID=YES``
* the config file currently being read is tracked in ``SOURCETREE_CURRENT_CONFIGFILE`` so diagnostics can name their source

feature: let reuuid address single nodes



* `craftorder` now emits an amalgamation in front of a dependent that declares one of its shadowed constituents, so the build order stays correct while only the amalgamation (not the standalone constituent) is crafted
* `dbstatus` no longer reports a missing stash for a sourcetree that only holds a comment (`no-fs`) node, which previously made `mulle-sde craft` abort with an internal error right after a sync
* `sync` no longer resolves `latest-*` tags against the remote host when the node will be symlinked from ``MULLE_FETCH_SEARCH_PATH`,` avoiding pointless host API calls and rate limits


feature: extend sourcetree graph output


## 1.8.0




* `--recurse`/`--recursive` now operate on the shared sourcetree and accept the short `-r` alias
* Default graph options ignore `mulle-objc-tools` instead of `mulle-objc-list`

* new command dblist
* new command graphviz

* properly use `MULLE_SDE_REFLECT_DIR` in created file paths


### 1.7.0

* improvements and fixes to mulle-sourcetree-to-cmake and command handling

### 1.6.4



* support for no-actual-build (needed for "none" projects with a sourcetree)
