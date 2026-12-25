#!/usr/bin/env zsh

source ${0:A:h:h}/chuchu.plugin.zsh

typeset -gi failures=0

assert_target() {
  local line=$1 expected=$2 REPLY
  .chuchu_target "$line"
  if [[ $REPLY == $expected ]]; then
    print "ok   ${(q-)line} -> ${(q-)REPLY}"
  else
    print "FAIL ${(q-)line}: expected ${(q-)expected}, got ${(q-)REPLY}"
    (( failures++ ))
  fi
}

assert_eq() {
  local name=$1 expected=$2 actual=$3
  if [[ $actual == $expected ]]; then
    print "ok   $name"
  else
    print "FAIL $name: expected ${(q-)expected}, got ${(q-)actual}"
    (( failures++ ))
  fi
}

assert_target 'kubectl exec -it api-7f9c -- sh' api-7f9c
assert_target 'kubectl -n prod exec -it -c app api-7f9c -- sh' api-7f9c
assert_target 'kubectl exec --namespace=prod pod/api-7f9c -- ls' api-7f9c
assert_target 'kubectl exec -itn prod api-7f9c -- sh' api-7f9c
assert_target 'kubectl exec -ndev api-7f9c -- sh' api-7f9c
assert_target 'kubectl get pods' ''
assert_target 'kubectl run x --image=busybox -- exec' ''
assert_target 'kubectl exec -f pod.yaml -- sh' ''
assert_target 'kubectl -v 6 --context prod exec api-7f9c -- sh' api-7f9c
assert_target 'kubectl get pod exec' ''
assert_target 'kubectl -n exec get pods' ''

assert_target 'docker exec -it -u root web-1 bash' web-1
assert_target 'docker container exec -e FOO=bar web-1 bash' web-1
assert_target 'docker compose exec -w /app api sh' api
assert_target 'docker compose -f compose.yml -p app exec api sh' api
assert_target 'docker --context prod exec web-1 sh' web-1
assert_target 'docker run alpine exec foo' ''
assert_target 'docker ps' ''

assert_target 'ssh prod-bastion' prod-bastion
assert_target 'ssh -i ~/.ssh/id -p 2222 deploy@prod-bastion' prod-bastion
assert_target 'ssh -vp 2222 prod-bastion uptime' prod-bastion
assert_target 'ssh -lbob -p2222 prod-bastion' prod-bastion
assert_target 'ssh -i/keys/me prod-bastion' prod-bastion
assert_target 'ssh ssh://deploy@prod-bastion:2222' prod-bastion
assert_target 'ssh ssh://prod-bastion/' prod-bastion
assert_target 'ssh deploy@corp@prod-bastion' prod-bastion
assert_target 'ssh deploy@2001:db8::1' 2001:db8::1
assert_target 'ssh ssh://deploy@[2001:db8::1]:2222' 2001:db8::1
assert_target 'ssh -o StrictHostKeyChecking=no prod-bastion' prod-bastion

assert_target 'FOO=1 command kubectl exec api-7f9c -- sh' api-7f9c
assert_target '/usr/bin/ssh prod-bastion' prod-bastion
assert_target 'kubectl exec api-7f9c -- env | grep FOO' api-7f9c
assert_target 'echo hi && ssh prod-bastion' ''
assert_target 'ls "ssh prod-bastion"' ''
assert_target '' ''

.my_parse_mosh() { REPLY=$1 }
CHUCHU_PARSERS[mosh]=.my_parse_mosh
assert_target 'mosh prod-bastion' prod-bastion

local REPLY a b
.chuchu_color api-7f9c; a=$REPLY
.chuchu_color api-7f9c; b=$REPLY
assert_eq 'same name gives same color' $a $b
assert_eq 'color comes from the palette' 1 $(( ${CHUCHU_COLORS[(Ie)$a]} > 0 ))
# Pinned: changing the hash recolors every user's hosts
.chuchu_color abc-0; assert_eq 'abc-0 keeps its color' '#122341' $REPLY
.chuchu_color def-0; assert_eq 'def-0 keeps its color' '#311936' $REPLY
.chuchu_color web-1; assert_eq 'web-1 keeps its color' '#122341' $REPLY
local -A seen
for name in api-{1..100}; do .chuchu_color $name; seen[$REPLY]=1; done
assert_eq 'names spread over the whole palette' ${#CHUCHU_COLORS} ${#seen}

local -a saved=($CHUCHU_COLORS)
CHUCHU_COLORS=()
.chuchu_color api-7f9c
assert_eq 'empty palette gives no color' '' "$REPLY"
CHUCHU_COLORS=($saved)

chuchu help >/dev/null; assert_eq 'help succeeds' 0 $?
chuchu nope 2>/dev/null; assert_eq 'unknown command fails' 1 $?
assert_eq 'color prints the mapped color' '#122341' "$(chuchu color abc-0)"

assert_eq 'no escape sequence when not a terminal' '' "$(.chuchu_preexec '' '' 'ssh prod-bastion')"

# An error ends the subshell with status 0, so compare the output instead
local plugin=${0:A:h:h}/chuchu.plugin.zsh
assert_eq 'works under unusual user shell options' 'api-7f9c prod-bastion #122341' "$(
  setopt KSH_ARRAYS SH_WORD_SPLIT NO_UNSET EXTENDED_GLOB GLOB_SUBST WARN_CREATE_GLOBAL
  source $plugin
  typeset REPLY=
  .chuchu_target 'kubectl -n prod exec -it api-7f9c -- sh | grep x'; print -rn -- "$REPLY "
  .chuchu_target 'ssh -p 2222 deploy@prod-bastion'; print -rn -- "$REPLY "
  .chuchu_color abc-0; print -rn -- "$REPLY"
)"

in_shell() { env -u FPATH zsh -f -c "$1" 2>&1 }

assert_eq 'a relative source adds an absolute fpath entry' ${plugin:h}/functions \
  "$(in_shell "cd ${(q)plugin:h}/tests; source ../chuchu.plugin.zsh; print -r -- \$fpath[-1]")"
local tmp=$(mktemp -d)
trap 'rm -rf $tmp' EXIT
ln -s $plugin $tmp/link.zsh
assert_eq 'sourcing through a symlink finds the functions' ${plugin:h}/functions \
  "$(in_shell "source ${(q)tmp}/link.zsh; print -r -- \$fpath[-1]")"
assert_eq 'loads under err_return' '#122341' "$(in_shell "setopt err_return; source ${(q)plugin}; chuchu color abc-0")"

assert_eq 'aliases do not leak into the functions' '#122341' \
  "$(in_shell "alias print='echo aliased' local='echo aliased' typeset='echo aliased'
source ${(q)plugin}
chuchu color abc-0")"
for opt in ignore_braces ignore_close_braces sh_glob; do
  assert_eq "loads under $opt and keeps the user options" "#122341 on on" \
    "$(in_shell "setopt $opt; source ${(q)plugin}; print \$(chuchu color abc-0) \$options[aliases] \$options[${opt//_}]")"
done
assert_eq 'keeps aliases off when the user turned them off' off \
  "$(in_shell "setopt no_aliases; source ${(q)plugin}; print \$options[aliases]")"

assert_eq 'completion is registered after compinit and removed on unload' '_chuchu 0' \
  "$(in_shell "autoload -Uz compinit; compinit -u -D
source ${(q)plugin}
print -rn -- \"\$_comps[chuchu] \"
chuchu_plugin_unload
print -r -- \${+_comps[chuchu]}")"

chuchu_plugin_unload
assert_eq 'unload removes preexec hook' 0 ${${preexec_functions[(Ie).chuchu_preexec]}:-0}
assert_eq 'unload removes functions' '' "${(k)functions[(I)(.|_|)chuchu*]}"
assert_eq 'unload removes the fpath entry' 0 ${fpath[(Ie)${plugin:h}/functions]}

(( failures )) && { print "\n$failures failure(s)"; exit 1 }
print "\nall passed"
