# shellcheck shell=bash
#
#   Copyright (c) 2018 Nat! - Mulle kybernetiK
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
MULLE_SOURCETREE_REUUID_SH='included'


sourcetree::reuuid::usage()
{
   [ "$#" -ne 0 ] && log_error "$1"

    cat <<EOF >&2
Usage:
   ${MULLE_USAGE_NAME} reuuid [options] [<node> ...]

   Populate configuration with fresh UUIDs. This is necessary if you copy a
   project. And intend to use it together with the old project.
   You should \`reset\` the database afterwards.

   Without arguments all nodes of the current sourcetree get a fresh UUID.
   With arguments only the given nodes are changed. Nodes are specified by
   address or UUID, just like with \`remove\`.

   A UUID identifies exactly one nodeline and must be unique in the universe.
   If \`mulle-sde dependency doctor\` reports a duplicate UUID, \`reuuid\` the
   offending node in the sourcetree that the report names.

   Changing all nodes will lose all '#' comments. Changing single nodes keeps
   them.

Options:
   --if-present          : don't fail if a node does not exist
   --no-fuzzy            : require the node argument to be exact
   --regex               : interpret the node argument as a regular expression

EOF
  exit 1
}


sourcetree::reuuid::do()
{
   log_entry "sourcetree::reuuid::do" "$@"

   local config="$1"

   local nodelines
   local nodeline
   local output

   nodelines="`sourcetree::cfg::read "${config}"`" || exit 1

   [ -z "${nodelines}" ] && return 0

   local _branch
   local _address
   local _fetchoptions
   local _nodetype
   local _marks
   local _raw_userinfo
   local _tag
   local _url
   local _uuid
   local _userinfo

   .foreachline nodeline in ${nodelines}
   .do
      sourcetree::nodeline::parse "${nodeline}"  # memo: :_marks used raw

      sourcetree::node::r_uuidgen
      _uuid="${RVAL}"

      sourcetree::node::_r_to_nodeline
      r_add_line "${output}" "${RVAL}"
      output="${RVAL}"
   .done

   sourcetree::cfg::write "${config}" "${output}"
}


#
# Change the UUID of a single node. Unlike reuuid::do this keeps the position
# of the nodeline and all '#' comments in the config file.
#
sourcetree::reuuid::do_node()
{
   log_entry "sourcetree::reuuid::do_node" "$@"

   local input="$1"
   local if_exists="$2"

   local oldnodeline
   local newnodeline

   if ! sourcetree::commands::r_get_nodeline_by_input "${input}" 'YES'
   then
      if [ "${if_exists}" = 'YES' ]
      then
         log_verbose "No node found for \"${input}\", ignoring"
         return 0
      fi
      log_error "No node found for \"${input}\""
      return 2
   fi
   oldnodeline="${RVAL}"

   local _branch
   local _address
   local _fetchoptions
   local _nodetype
   local _marks
   local _raw_userinfo
   local _tag
   local _url
   local _uuid
   local _userinfo

   sourcetree::nodeline::parse "${oldnodeline}"  # memo: :_marks used raw

   local olduuid
   local newuuid

   olduuid="${_uuid}"

   sourcetree::node::r_uuidgen
   _uuid="${RVAL}"
   newuuid="${_uuid}"

   if [ "${olduuid}" = "${newuuid}" ]
   then
      log_info "UUID of \"${_address}\" did not change"
      return 0
   fi

   sourcetree::node::_r_to_nodeline
   newnodeline="${RVAL}"

   sourcetree::commands::change_nodeline_uuid "${oldnodeline}" \
                                              "${newnodeline}" \
                                              "${newuuid}"
}


sourcetree::reuuid::main()
{
   log_entry "sourcetree::reuuid::main" "$@"

   local OPTION_IF_EXISTS='NO'
   local OPTION_FUZZY='YES'
   local OPTION_REGEX='NO'

   #
   # this is the repair path, we must be able to read broken UUIDs (and
   # replace them)
   #
   MULLE_SOURCETREE_ALLOW_MALFORMED_UUID='YES'

   while [ $# -ne 0 ]
   do
      case "$1" in
         -h*|--help|help)
            sourcetree::reuuid::usage
         ;;

         --if-present|--if-exists)
            OPTION_IF_EXISTS='YES'
         ;;

         --error-if-missing)
            OPTION_IF_EXISTS='NO'
         ;;

         --fuzzy)
            OPTION_FUZZY='YES'
         ;;

         --no-fuzzy)
            OPTION_FUZZY='NO'
         ;;

         --regex)
            OPTION_REGEX='YES'
         ;;

         --no-regex)
            OPTION_REGEX='NO'
         ;;

         -*)
            log_error "${MULLE_EXECUTABLE_FAIL_PREFIX}: Unknown reuuid option $1"
            sourcetree::reuuid::usage
         ;;

         *)
            break
         ;;
      esac

      shift
   done

   if [ "$#" -eq 0 ]
   then
      log_info "Create new UUIDs for sourcetree ${C_RESET_BOLD}${SOURCETREE_CONFIG_NAME%%:*}"
      sourcetree::reuuid::do "${SOURCETREE_START}" || exit 1
   else
      local input
      local rc

      rc=0
      while [ $# -ne 0 ]
      do
         input="$1"
         shift

         log_info "Create new UUID for \"${input}\""
         sourcetree::reuuid::do_node "${input}" "${OPTION_IF_EXISTS}" || rc=$?
      done

      [ "${rc}" -eq 0 ] || exit 1
   fi

   log_info "${C_VERBOSE}Don't forget to \`reset\` affected databases."$'\n'"${C_RESET_BOLD}   mulle-sde clean all"
}


sourcetree::reuuid::initialize()
{
   log_entry "sourcetree::reuuid::initialize"

   include "sourcetree::commands"
   include "sourcetree::db"
   include "sourcetree::node"
   include "sourcetree::nodeline"
}


sourcetree::reuuid::initialize

:
