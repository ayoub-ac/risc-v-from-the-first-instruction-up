# env.sh - tools of the book in WSL: source tools/env.sh
source ~/eda/oss-cad-suite/environment
[ -e ~/eda/enlaces/libz.so ] && export LIBRARY_PATH=$HOME/eda/enlaces${LIBRARY_PATH:+:$LIBRARY_PATH}
