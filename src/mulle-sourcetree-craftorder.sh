# shellcheck shell=bash
#
#   Copyright (c) 2017 Nat! - Mulle kybernetiK
#   All rights reserved.
#
#   Redistribution and use in source and binary forms, with or without
#   modification, are permitted provided that the following conditions are met:
#
#   Redistributions of source code must retain the above copyright notice, this
#   list of conditions and the following disclaimer.
#
#   Redistributions in binary form must reproduce the above copyright notice,
#   this list of conditions and the following disclaimer in the documentation
#   and/or other materials provided with the distribution.
#
#   Neither the name of Mulle kybernetiK nor the names of its contributors
#   may be used to endorse or promote products derived from this software
#   without specific prior written permission.
#
#   THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
#   AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
#   IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
#   ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE
#   LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR
#   CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF
#   SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS
#   INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN
#   CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE)
#   ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE
#   POSSIBILITY OF SUCH DAMAGE.
#
MULLE_SOURCETREE_CRAFTORDER_SH='included'


include "sourcetree::walk"
include "version"

sourcetree::craftorder::usage()
{
   [ $# -ne 0 ] && log_error "$1"

   cat <<EOF >&2
Usage:
   ${MULLE_USAGE_NAME} craftorder [options]

   Print all sourcetree addresses that are marked as "build" (i.e. don't
   have the mark "no-build")

   In a make based project, this can be used to build everything like this:

      ${MULLE_EXECUTABLE_NAME} craftorder | while read address
      do
         ( cd "\${address}" ; make ) || break
      done

Options:
   --callback <f>         : a callback function to modify the output
   --output-eval          : resolve variables in the output
   --output-no-marks      : don't output marks of sourcetree node
   --print-qualifier      : prints qualifier for sourcetree marks, then exits
EOF
  exit 1
}


sourcetree::craftorder::r_create_filename()
{
   local filename="$1"

   if [ "${SOURCETREE_MODE}" = "share" -a \
        "${OPTION_PRINT_ENV}" = 'YES' -a \
        ! -z "${MULLE_SOURCETREE_STASH_DIR}" -a \
        "${MULLE_SOURCETREE_STASH_DIR}" != "${MULLE_VIRTUAL_ROOT}" ]
   then
      local reduce

      reduce="${filename#${MULLE_SOURCETREE_STASH_DIR}}"
      if [ "${reduce}" != "${filename}" ]
      then
         filename='${MULLE_SOURCETREE_STASH_DIR}'"${reduce}"
      fi
   fi

   if [ "${OPTION_ABSOLUTE}" = 'NO' ]
   then
      filename="${filename#"${MULLE_VIRTUAL_ROOT}/"}"
   fi

   RVAL="${filename%#*}"
}


#
# _filename
# _datasource
# _marks
# _remainder_collection
# _address
# _nodetype
# _raw_userinfo
#
sourcetree::craftorder::__augment_line()
{
   # kind of a walk thing and very tedious
   log_walk_entry "sourcetree::craftorder::__augment_line" "$@"

   local filename

   sourcetree::craftorder::r_create_filename "${_filename}"
   filename="${RVAL}"

#
# this is done in mulle-craft now due to multi-platform crafting
#
#   if sourcetree::marks::disable "${_marks}" "craft"
#   then
#      log_debug "${filename} removed due to no-craft mark"
#      return 0
#   fi

   if ! find_line "${_remainder_collection}" "${filename}"
   then
      return 0
   fi

   # remove file from remainders
   # we only remove the first file in the hope we can collect augmentations
   # for duplicates as well

   r_remove_line_once "${_remainder_collection}" "${filename}"
   _remainder_collection="${RVAL}"

   local marks

   marks="${_marks}"
   if [ ! -z "${OPTION_CALLBACK}" ]
   then
      if "${OPTION_CALLBACK}" "${_datasource}" "${_address}" "${_nodetype}" "${marks}" "${filename}"
      then
         marks="${RVAL}"
         if [ "${marks}" != "${_marks}" ]
         then
            log_debug "Augmented ${filename} with marks \"${marks}\" from ${_datasource#"${MULLE_USER_PWD}/"}${_address}"
         fi
      fi
   fi


   if [ "${OUTPUT_RAW_USERINFO}" = 'YES' ]
   then
      printf "%s\n" "${filename};${marks};${_raw_userinfo}"
   else
      printf "%s\n" "${filename};${marks}"
   fi

   if [ -z "${_remainder_collection}" ]
   then
      log_debug "Done with collection"
      return 2   # signal done but no error
   fi

   return 0
}

#
# _filename
#
sourcetree::craftorder::__collect_line()
{
#   log_entry "sourcetree::craftorder::__collect_line" "$@"

   local filename

   sourcetree::craftorder::r_create_filename "${_filename}"
   filename="${RVAL}"

#
# this is done in mulle-craft now due to multi-platform crafting
#
#   if sourcetree::marks::disable "${_marks}" "craft"
#   then
#      log_debug "${filename} removed due to no-craft mark"
#      return 0
#   fi

   printf "%s\n" "${filename}"
}


sourcetree::craftorder::r_augment_marks()
{
   log_entry "sourcetree::craftorder::r_augment_marks" "$@"

   local craftorder_collection="$1"
   local augmented_collection="$2"

   local filename
   local lines
   local duplicates
   local line

   .foreachline filename in ${craftorder_collection}
   .do
      if find_line "${duplicates}" "${filename}"
      then
         .continue
      fi
      r_add_line "${duplicates}" "${filename}"
      duplicates="${RVAL}"

      r_escaped_grep_pattern "${filename}"
      line="`grep -E -e "^${RVAL};" <<< "${augmented_collection}"`"

      r_add_line "${lines}" "${line}"
      lines="${RVAL}"
   .done

   RVAL="${lines}"
}


#
# Given the filename of a shadowed constituent, return
# "name<TAB>owner-filename" in RVAL. Returns 1 if the constituent does not
# belong to a node of the craftorder.
#
# A constituent of an amalgamation is addressed inside of its owner, e.g.
#
#    ${MULLE_SOURCETREE_STASH_DIR}/MulleFoundationBase/src/MulleObjCTimeFoundation
#
# or (when the craftorder is printed relative)
#
#    other/owner/src/part
#
# The owner is the longest prefix of the filename that is itself a node of
# the craftorder. That works for stash paths, absolute paths and relative
# addresses alike.
#
sourcetree::craftorder::r_amalgamation_owner()
{
   local filename="$1"
   local lines="$2"

   local candidate
   local line
   local owner

   local tab=$'\t'

   owner=""

   while IFS= read -r line
   do
      [ -z "${line}" ] && continue

      candidate="${line%;*}"

      if [ "${candidate}" = "${filename}" ]
      then
         continue
      fi

      case "${filename}" in
         "${candidate}/"*)
            if [ ${#candidate} -gt ${#owner} ]
            then
               owner="${candidate}"
            fi
         ;;
      esac
   done <<< "${lines}"

   [ -z "${owner}" ] && return 1

   r_basename "${filename}"

   RVAL="${RVAL}${tab}${owner}"
   return 0
}


#
# RVAL: the complete craftorder line for the given filename, or empty
#
sourcetree::craftorder::r_line_for_filename()
{
   local lines="$1"
   local filename="$2"

   local line

   RVAL=""

   while IFS= read -r line
   do
      [ -z "${line}" ] && continue
      if [ "${line%;*}" = "${filename}" ]
      then
         RVAL="${line}"
         return 0
      fi
   done <<< "${lines}"

   return 1
}


#
# Add "key<TAB>value" to a newline separated map. An existing entry with the
# same key is replaced.
#
sourcetree::craftorder::_shadow_map_set()
{
   local map="$1"
   local key="$2"
   local value="$3"

   local entry
   local result

   local tab=$'\t'
   local delim=""

   result=""

   while IFS= read -r entry
   do
      [ -z "${entry}" ] && continue
      case "${entry}" in
         "${key}${tab}"*)
            .continue
         ;;
      esac

      result="${result}${delim}${entry}"
      delim=$'\n'
   done <<< "${map}"

   if [ -z "${result}" ]
   then
      RVAL="${key}${tab}${value}"
   else
      RVAL="${result}"$'\n'"${key}${tab}${value}"
   fi
}


#
# RVAL: the value stored for key, returns 1 if there is none
#
sourcetree::craftorder::_shadow_map_get()
{
   local map="$1"
   local key="$2"

   local entry

   local tab=$'\t'

   RVAL=""

   while IFS= read -r entry
   do
      [ -z "${entry}" ] && continue
      case "${entry}" in
         "${key}${tab}"*)
            RVAL="${entry#"${key}${tab}"}"
            return 0
         ;;
      esac
   done <<< "${map}"

   return 1
}


#
# Can the given line be moved in front of a dependent node without breaking
# the build order of its own dependencies?
#
# An in-order walk emits the dependencies of a node before the node. So a node
# that is moved forward must have all of its (buildable) dependencies emitted
# already. If that is not the case, the caller pulls the dependencies forward
# along with the node (see _emit_line_with_dependencies).
#
# This reads the sourcetree config of the node, which is what the walk used
# as well. Conditional marks are ignored, which makes the check conservative.
#
#
# RVAL: newline separated names of the buildable dependencies of the node.
#       Returns 1 if the node has no sourcetree config to read.
#
sourcetree::craftorder::r_dependencies()
{
   local ownerline="$1"

   local configfile
   local directory
   local line
   local marks
   local name
   local names
   local nodetype
   local ownername
   local rest

   directory="${ownerline%;*}"

   r_expanded_string "${directory}"
   directory="${RVAL}"

   case "${directory}" in
      /*)
      ;;

      *)
         directory="${MULLE_VIRTUAL_ROOT}/${directory}"
      ;;
   esac

   if [ -f "${directory}/.mulle/etc/sourcetree/config" ]
   then
      configfile="${directory}/.mulle/etc/sourcetree/config"
   elif [ -f "${directory}/.mulle/share/sourcetree/config" ]
   then
      configfile="${directory}/.mulle/share/sourcetree/config"
   else
      # no config, so no dependencies to violate
      return 1
   fi

   r_basename "${directory}"
   ownername="${RVAL}"

   while IFS= read -r line || [ ! -z "${line}" ]
   do
      case "${line}" in
         ''|'#'*)
            continue
         ;;
      esac

      name="${line%%;*}"

      rest="${line#*;}"
      nodetype="${rest%%;*}"
      rest="${rest#*;}"
      marks="${rest%%;*}"

      # comments and errors are not nodes
      case "${nodetype}" in
         'comment'|'error')
            continue
         ;;
      esac

      # only nodes that are actually built can violate the order
      if sourcetree::marks::disable "${marks}" "build"
      then
         continue
      fi

      # constituents are provided by an amalgamation, which is handled by
      # the caller
      if sourcetree::marks::disable "${marks}" "share-shirk"
      then
         continue
      fi

      r_basename "${name}"
      name="${RVAL}"

      if [ "${name}" = "${ownername}" ]
      then
         continue
      fi

      r_add_line "${names}" "${name}"
      names="${RVAL}"
   done < "${configfile}"

   RVAL="${names}"
   return 0
}


sourcetree::craftorder::r_dependencies_are_met()
{
   local ownerline="$1"
   local emitted="$2"

   local dependencies
   local name

   if ! sourcetree::craftorder::r_dependencies "${ownerline}"
   then
      return 0
   fi

   dependencies="${RVAL}"

   .foreachline name in ${dependencies}
   .do
      if ! find_line "${emitted}" "${name}"
      then
         log_fluff "Dependency \"${name}\" of \"${ownerline%;*}\" is not built yet"
         return 1
      fi
   .done

   return 0
}


#
# RVAL: the craftorder line for a node with the given basename that is
#       actually crafted. Shadowed constituents are skipped, they are
#       provided by their amalgamation. Returns 1 if there is no such line.
#
sourcetree::craftorder::r_buildable_line_for_name()
{
   local lines="$1"
   local name="$2"

   local line
   local marks

   while IFS= read -r line
   do
      [ -z "${line}" ] && continue

      marks="${line##*;}"
      if sourcetree::marks::disable "${marks}" "share-shirk"
      then
         continue
      fi

      r_basename "${line%;*}"
      if [ "${RVAL}" = "${name}" ]
      then
         RVAL="${line}"
         return 0
      fi
   done <<< "${lines}"

   return 1
}


#
# Append line to RESULT, but emit the dependencies of the node that are still
# missing before it. This keeps the build order correct when a node has to be
# moved in front of a dependent but its own dependencies are still behind it
# in the walk order.
#
# RESULT, EMITTED, EMITTING and HOISTED are provided by r_remove_amalgamated.
#
sourcetree::craftorder::_emit_line_with_dependencies()
{
   local line="$1"
   local lines="$2"

   local dependencies
   local dep
   local depline
   local name

   r_basename "${line%;*}"
   name="${RVAL}"

   if find_line "${EMITTED}" "${name}"
   then
      return 0
   fi

   # a cycle can not be satisfied, keep the walk order
   if find_line "${EMITTING}" "${name}"
   then
      log_fluff "Cyclic dependency at \"${name}\", not pulling dependencies"
      return 0
   fi

   r_add_line "${EMITTING}" "${name}"
   EMITTING="${RVAL}"

   if sourcetree::craftorder::r_dependencies "${line}"
   then
      dependencies="${RVAL}"

      .foreachline dep in ${dependencies}
      .do
         if find_line "${EMITTED}" "${dep}"
         then
            .continue
         fi

         if sourcetree::craftorder::r_buildable_line_for_name "${lines}" "${dep}"
         then
            depline="${RVAL}"
            sourcetree::craftorder::_emit_line_with_dependencies "${depline}" "${lines}"
         fi
      .done
   fi

   r_add_line "${RESULT}" "${line}"
   RESULT="${RVAL}"
   r_add_line "${EMITTED}" "${name}"
   EMITTED="${RVAL}"

   # the main loop must not emit this line again
   r_add_line "${HOISTED}" "${name}"
   HOISTED="${RVAL}"

   r_remove_line_once "${EMITTING}" "${name}"
   EMITTING="${RVAL}"
}


#
# MEMO: this is only useful if we get the constituents of mulle-core though
#       they are not really "built" (so need MATCHES build OR MATCHES no-share-shirk)
#
# Removing the shadowed constituents is correct, but it also removes the build
# order edge from a dependent of a constituent to the amalgamation that
# provides it. So if the dependent is emitted before the amalgamation, the
# amalgamation is moved in front of the dependent. If its own dependencies are
# still behind it in the walk order, they are pulled forward as well, so the
# moved amalgamation is never built before them.
#
sourcetree::craftorder::r_remove_amalgamated()
{
   log_entry "sourcetree::craftorder::r_remove_amalgamated" "$@"

   local lines="$1"

   local line
   local filename
   local marks
   local name
   local ownerline
   local ownername
   local paths
   local shadows

   local tab=$'\t'

   #
   # collect shadows (used to collect shadows and filter in one loop,
   # maybe thats still correct). I "fixed" this because of some weird
   # problems with the craftinfo order
   #
   .foreachline line in ${lines}
   .do
      marks="${line##*;}"

      # is its an augmented line
      if sourcetree::marks::disable "${marks}" "share-shirk"
      then
         filename="${line%;*}"

         # don't add it to results, also make sure that "proper" repo which
         # would exist in ${MULLE_SOURCETREE_STASH_DIR}, if it wasn't shadowed
         # by the amalgamation, isn't returned
         log_debug "${filename} is an amalgamation"

         if sourcetree::craftorder::r_amalgamation_owner "${filename}" "${lines}"
         then
            name="${RVAL%%"${tab}"*}"
            paths="${RVAL#*"${tab}"}"

            if sourcetree::craftorder::r_line_for_filename "${lines}" "${paths}"
            then
               sourcetree::craftorder::_shadow_map_set "${shadows}" \
                                                       "${name}" \
                                                       "${RVAL}"
               shadows="${RVAL}"
            fi
         fi
      fi
   .done

   local result
   local emitted
   local hoisted
   local LOOP_GUARD

   # used by _emit_line_with_dependencies
   local RESULT
   local EMITTED
   local EMITTING
   local HOISTED

   .foreachline line in ${lines}
   .do
      filename="${line%;*}"
      marks="${line##*;}"
      r_basename "${filename}"
      name="${RVAL}"

      log_debug "filename : ${filename}"
      log_debug "marks    : ${marks}"
      log_debug "name     : ${name}"

      # unbuilt constituents are provided by their amalgamation, they are
      # never built on their own
      if sourcetree::marks::disable "${marks}" "share-shirk"
      then
         log_debug "${filename} is an amalgamation"
         .continue
      fi

      if sourcetree::craftorder::_shadow_map_get "${shadows}" "${name}"
      then
         #
         # This node is a constituent of an amalgamation. The dependent must
         # be built after the amalgamation, so make sure the amalgamation is
         # in front of it.
         #
         ownerline="${RVAL}"
         LOOP_GUARD=0

         while [ ${LOOP_GUARD} -lt 10 ]
         do
            LOOP_GUARD=$((LOOP_GUARD + 1))

            r_basename "${ownerline%;*}"
            ownername="${RVAL}"

            if ! sourcetree::craftorder::_shadow_map_get "${shadows}" "${ownername}"
            then
               .break
            fi

            # an amalgamation can itself be a constituent of a larger one
            ownerline="${RVAL}"
         done

         if find_line "${emitted}" "${ownername}"
         then
            log_debug "${line%%;*} was shadowed by amalgamation ${ownername}"
            .continue
         fi

         if sourcetree::craftorder::r_dependencies_are_met "${ownerline}" "${emitted}"
         then
            log_debug "Moved amalgamation ${ownername} in front of ${line%%;*}"

            r_add_line "${result}" "${ownerline}"
            result="${RVAL}"
            r_add_line "${emitted}" "${ownername}"
            emitted="${RVAL}"
            r_add_line "${hoisted}" "${ownername}"
            hoisted="${RVAL}"
         else
            #
            # The amalgamation depends on nodes that the walk placed behind
            # it. Pull the amalgamation and its dependencies forward, so it
            # ends up in front of the dependent without being built before
            # its own dependencies.
            #
            log_debug "Move amalgamation ${ownername} and its dependencies in front of ${line%%;*}"

            RESULT="${result}"
            EMITTED="${emitted}"
            EMITTING=""
            HOISTED="${hoisted}"

            sourcetree::craftorder::_emit_line_with_dependencies "${ownerline}" "${lines}"

            result="${RESULT}"
            emitted="${EMITTED}"
            hoisted="${HOISTED}"
         fi
         .continue
      fi

      if find_line "${hoisted}" "${name}"
      then
         log_debug "${filename} was already moved in front of a dependent"
         .continue
      fi

      r_add_line "${result}" "${line}"
      result="${RVAL}"
      r_add_line "${emitted}" "${name}"
      emitted="${RVAL}"
   .done

   RVAL="${result}"
}


sourcetree::craftorder::output()
{
   log_entry "sourcetree::craftorder::output" "$@"

   local collection="$1"

   if [ "${OUTPUT_EVAL}" = 'YES' ]
   then
      local line

      .foreachline line in ${collection}
      .do
         eval "echo \"${line}\""
      .done
   else
      printf "%s\n" "${collection}"
   fi
}


sourcetree::craftorder::main()
{
   log_entry "sourcetree::craftorder::main" "$@"

   local OPTION_CALLBACK
   local OPTION_ABSOLUTE='NO'
   local OPTION_BEQUEATH='NO'   # default for craftorder
   local OUTPUT_MARKS='YES'
   local OUTPUT_DIRECTION='FORWARD'
   local OUTPUT_RAW_USERINFO='NO'
   local OPTION_OUTPUT_COLLECTION='NO'
   local OUTPUT_EVAL='NO'
   local OPTION_PRINT_ENV='YES'
   local OPTION_PLATFORM
   local OPTION_CONFIGURATION
   local OPTION_SDK
   local OPTION_VERSION

   local input
   local callbackscript
   local randomstring

   while [ $# -ne 0 ]
   do
      case "$1" in
         -h*|--help|help)
            sourcetree::craftorder::usage
         ;;

         --output-absolute)
            OPTION_ABSOLUTE='YES'
         ;;

         --output-relative)
            OPTION_ABSOLUTE='NO'
         ;;

         --backwards)
            OPTION_DIRECTION="BACKWARDS"
         ;;

         --callback)
            [ $# -eq 1 ] && sourcetree::craftorder::usage "Missing argument to \"$1\""
            shift

            #
            # remove possible cruft before function name
            #
            input="`grep -E -v '^#' <<< "$1" | sed -e '/^ *$/d' `"
            r_uuidgen
            randomstring="${RVAL:0:6}"
            callbackscript="_cb_${randomstring}_${input#function}"
            OPTION_CALLBACK="`echo ${callbackscript%%\(*}`"
            eval "function ${callbackscript}" || fail "Callback \"${input}\" could not be parsed"
         ;;

         --bequeath)
            OPTION_BEQUEATH='YES'
         ;;

         --no-bequeath)
            OPTION_BEQUEATH='NO'
         ;;

         --no-print-env)
            OPTION_PRINT_ENV='NO'
         ;;

         --no-output-marks|--output-no-marks)
            OUTPUT_MARKS='NO'
         ;;

         --output-raw-userinfo)
            OUTPUT_RAW_USERINFO='YES'
         ;;

         --output-eval)
            OUTPUT_EVAL='YES'
         ;;

         -*)
            sourcetree::craftorder::usage "Unknown craftorder option $1"
         ;;

         *)
            break
         ;;
      esac

      shift
   done

   [ "$#" -eq 0 ] || sourcetree::craftorder::usage "Superfluous arguments \"$*\""

   #
   # First we walk post-order to get the filenames in the proper order
   # of compilation.
   #
   # Then we need to run it in breadth-first again to collect the proper
   # marks, since marks on the top should override those on the bottom.
   #
   # Finally we need to output again in the first order
   #
   local mode

   mode="${SOURCETREE_MODE},no-trace"
   if [ "${OPTION_DIRECTION}" = 'BACKWARD' ]
   then
      r_comma_concat "${mode}" "backwards"
      mode="${RVAL}"
   fi
   if [ "${OPTION_BEQUEATH}" = 'NO' ]
   then
      r_comma_concat "${mode}" "no-bequeath"
      mode="${RVAL}"
   fi

   local qualifier

   # we need no-share-shirk listed to remove stuff from the amalgamations 
   # later in sourcetree::craftorder::r_remove_amalgamated
   qualifier="MATCHES build"
   if [ "${OUTPUT_MARKS}" = 'YES' ]
   then
      qualifier="MATCHES build OR MATCHES no-share-shirk"
   fi

   local _craftorder_collection
   local rc

   _craftorder_collection="`sourcetree::walk::do "" \
                                                 "" \
                                                 "${qualifier}" \
                                                 "${qualifier}" \
                                                 "${mode},in-order" \
                                                 "sourcetree::craftorder::__collect_line"`"
   rc=$?
   case "${rc}" in
      1)
         exit 1
      ;;
   esac

   if [ -z "${_craftorder_collection}" ]
   then
      log_info "Craftorder is empty"
      return 0
   fi

   log_info "Craftorder"

   if [ "${OUTPUT_MARKS}" = 'NO' ]
   then
      sourcetree::craftorder::output "${_craftorder_collection}"
      return 0
   fi

   log_fluff "Collected:"$'\n'"${C_RESET}${_craftorder_collection}"
   log_fluff "Collected: End"

   # remainder is used by sourcetree::walk::do, it should get inherited into
   # the subshell
   local _remainder_collection
   local _augmented_collection

   _remainder_collection="${_craftorder_collection}"

   _augmented_collection="`sourcetree::walk::do "" \
                                                "" \
                                                "${qualifier}" \
                                                "${qualifier}" \
                                                "${mode},breadth-order" \
                                                "sourcetree::craftorder::__augment_line"`"
   rc=$?

   case "${rc}" in
      1)
         exit 1
      ;;
   esac


   local lines

   sourcetree::craftorder::r_augment_marks "${_craftorder_collection}" \
                                           "${_augmented_collection}"
   lines="${RVAL}"
   log_fluff "After augmenting lines with marks:"$'\n'"${C_RESET}${lines}"
   log_fluff "After augmenting lines with marks: End"

   sourcetree::craftorder::r_remove_amalgamated "${lines}"
   lines="${RVAL}"

   log_fluff "After removing amalgamations:"$'\n'"${C_RESET}${lines}"

   log_fluff "After removing amalgamations: End"

   sourcetree::craftorder::output "${lines}"
}


:
