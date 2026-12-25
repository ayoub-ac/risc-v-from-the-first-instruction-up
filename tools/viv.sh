#!/bin/bash
# viv.sh script.tcl args... - runs one Tcl script with Vivado in an empty folder; the scripts find the folder of the repository in $BOOK
# Shows the lines that begin with @@ and the errors; the complete log is out/log/<script>.log
#   VIVADO: the folder of your installation, if it is not ~/Xilinx/2025.2/Vivado
export BOOK=$(cd "$(dirname "$0")/.." && pwd) LC_ALL=${LC_ALL:-en_US.UTF-8} PATH=${VIVADO:-$HOME/Xilinx/2025.2/Vivado}/bin:$PATH
command -v vivado > /dev/null || { echo "vivado not found: set VIVADO to the folder of your installation"; exit 1; }
s=$(realpath "$1"); shift
tag=${TAG:-$(basename "$s" .tcl)}; mkdir -p "$BOOK/out/log" "$BOOK/out/dcp"
w=$(mktemp -d); cd "$w" || exit 1
nice -n 19 vivado -mode batch -nojournal -log v.log -source "$s" -tclargs "$@" > out.txt 2>&1; e=$?
cp out.txt "$BOOK/out/log/$tag.log"
grep "^@@\|^ERROR\|^CRITICAL\|^BUILD" out.txt; cd /; rm -r "$w"
echo "$tag ended with $e"; exit $e
