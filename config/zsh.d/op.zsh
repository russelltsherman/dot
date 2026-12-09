
# if 1password cli tool is installed configure it to integrate with biometric auth
if chk::command "op"
then
    source ~/.config/op/plugins.sh
    export OP_BIOMETRIC_UNLOCK_ENABLED=true
    eval $(op signin)
fi