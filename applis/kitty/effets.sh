#!/bin/sh
# Active les effets (curseur fluide, secousse) seulement si le compilateur de shaders (paquet shader-slang) est installé.
command -v slangc >/dev/null 2>&1 && echo 'custom_shaders cursor-trail-motion-blur screen-shake'
exit 0
