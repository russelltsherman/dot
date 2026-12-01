
# if the active profile file exists we will set the ACTIVE_PROFILE env var to it's contents
# this will allow us to scope systems to use the correct configuration for the given profile

if [[ ! -d "${XDG_CONFIG_HOME}/active" ]]
then
  mkdir -p "${XDG_CONFIG_HOME}/active"
fi

file="${XDG_CONFIG_HOME}/active/profile"

function active_profile() {
  if [[ -f "$file" ]]
  then
    active="$(cat "$file")"
  fi
  printf $active
}

# resolve a profile name or alias to its canonical profile name.
# each profile may declare aliases (one per line) in an "aliases" file
# stored alongside its resources at ${HOME}/.config/profiles/<name>/aliases.
# the canonical directory name always resolves to itself.
# prints "none" and returns 1 when no profile matches.
function resolve_profile() {
  local input="$1"
  local profiles_dir="${HOME}/.config/profiles"
  local dir name a

  for dir in "$profiles_dir"/*(N/); do   # N=nullglob, /=dirs only
    name="${dir:t}"                       # basename

    # canonical name always matches itself
    [[ "$input" == "$name" ]] && { printf '%s' "$name"; return 0; }

    if [[ -f "$dir/aliases" ]]; then
      for a in ${(f)"$(< "$dir/aliases")"}; do   # split on newlines
        [[ "$input" == "$a" ]] && { printf '%s' "$name"; return 0; }
      done
    fi
  done

  printf 'none'
  return 1
}

function be(){
  profile="$(resolve_profile "${1:-$(active_profile)}")"

  if [ "$ACTIVE_PROFILE" != "$profile" ]
  then
    echo "changing active profile from $ACTIVE_PROFILE to $profile"
    echo "$profile" > "$file"
  else
    # echo "$ACTIVE_PROFILE"
    :
  fi

  ACTIVE_PROFILE="$profile"
  export ACTIVE_PROFILE

  # refresh pgpss configuration
  if [[ -f ${HOME}/.config/profiles/${profile}/pgpass ]]
  then
    find ~/.pgpass -maxdepth 1 -type f -exec rm -rf {} \;
    cp -r -f ${HOME}/.config/profiles/${profile}/pgpass  ${HOME}/.pgpass
  fi

  # refresh aws configuration
  find ~/.aws -maxdepth 1 -type f -exec rm -rf {} \;
  if [[ -d ${HOME}/.config/profiles/${profile}/aws ]]
  then
    cp -r -f ${HOME}/.config/profiles/${profile}/aws/*  ${HOME}/.aws
  fi

  # refresh forgejo configuration
  find ~/.config/forgejo -maxdepth 1 -type f -exec rm -rf {} \;
  if [[ -d ${HOME}/.config/profiles/${profile}/forgejo ]]
  then
    cp -r -f ${HOME}/.config/profiles/${profile}/forgejo/*  ${HOME}/.config/forgejo
  fi

  # refresh github configuration
  find ~/.config/github -maxdepth 1 -type f -exec rm -rf {} \;
  if [[ -d ${HOME}/.config/profiles/${profile}/github ]]
  then
    cp -r -f ${HOME}/.config/profiles/${profile}/github/*  ${HOME}/.config/github
  fi

  # refresh gitlab configuration
  find ~/.config/gitlab -maxdepth 1 -type f -exec rm -rf {} \;
  if [[ -d ${HOME}/.config/profiles/${profile}/gitlab ]]
  then
    cp -r -f ${HOME}/.config/profiles/${profile}/gitlab/*  ${HOME}/.config/gitlab
  fi

  # refresh graphite configuration
  find ~/.config/graphite/user_config -maxdepth 1 -type f -exec rm -rf {} \;
  if [[ -d ${HOME}/.config/profiles/${profile}/graphite ]]
  then
    cp -r -f ${HOME}/.config/profiles/${profile}/graphite/*  ${HOME}/.config/graphite
  fi

  # refresh ssh configuration
  find ~/.ssh -maxdepth 1 -type f -exec rm -rf {} \;
  if [[ -d ${HOME}/.config/profiles/${profile}/ssh ]] 
  then
    cp -r -f ${HOME}/.config/profiles/${profile}/ssh/*  ${HOME}/.ssh
    # refresh ssh-agent keys
    ssh-add -D &> /dev/null
    for key in ${HOME}/.ssh/id_*; do
      if grep -q PRIVATE "$key"; then
          ssh-add "$key" &> /dev/null
      fi
    done
    # ssh-add -l
  fi

  # clear kubectl configuration
  rm -rf ${HOME}/.kube

  # refresh mfa configuration
  find ${HOME}/.config/mfa -maxdepth 1 -type f -exec rm -rf {} \;
  if [[ -d ${HOME}/.config/profiles/${profile}/mfa ]] 
  then
    key_count=$(ls ${HOME}/.config/profiles/${profile}/mfa | wc -l)
    if [[ ! $key_count -eq 0 ]]
    then
      cp -f ${HOME}/.config/profiles/${profile}/mfa/*  ${HOME}/.config/mfa
    fi
  fi

  # if function called with argument reload shell
  if [[ ! $# -eq 0 ]]
  then
    zsh::reload
  fi

  # # run a profile hook function if one is defined (convention: <profile>())
  # if typeset -f "$profile" >/dev/null
  # then
  #   "$profile"
  # fi

  # load static env vars for profile
  if [[ -f ${HOME}/.config/profiles/${profile}/env ]] 
  then
    source ${HOME}/.config/profiles/${profile}/env
  fi
}
