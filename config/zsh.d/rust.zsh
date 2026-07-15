
# if cargo env file exists load it
if test -f "$HOME/.cargo/env"
then
  . "$HOME/.cargo/env"
fi
