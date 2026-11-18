# Invite « cockpit » — deux lignes reliées par une équerre, tons Encre.
#   ┌ ~/Documents/aer  ⎇ main ✱                                      08:12:40
#   └▸
# Le marqueur passe au rouge quand la commande précédente a échoué.

local cream='%F{#fff8ef}' muted='%F{#a89fb0}' accent='%F{222}' alert='%F{#ff8fa3}' frame='%F{#5d5568}'

ZSH_THEME_GIT_PROMPT_PREFIX="  ${muted}⎇ ${cream}"
ZSH_THEME_GIT_PROMPT_SUFFIX="%f"
ZSH_THEME_GIT_PROMPT_DIRTY=" ${accent}✱"
ZSH_THEME_GIT_PROMPT_CLEAN=""

PROMPT="${frame}┌ ${cream}%~\$(git_prompt_info)%f
${frame}└%(?.${accent}.${alert})▸%f "
RPROMPT="%(?..${alert}ERR %?%f  )${frame}%D{%H:%M:%S}%f"
