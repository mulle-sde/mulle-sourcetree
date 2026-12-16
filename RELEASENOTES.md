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
