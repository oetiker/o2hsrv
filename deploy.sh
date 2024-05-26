#!/bin/sh
set -e
set -x
V=$(cat VERSION)
T=o2hsrv
echo $V $(date +"%Y-%m-%d %H:%M:%S %z") $(git config user.name) '<'$(git config user.email)'>' >> CHANGES.new
echo >> CHANGES.new
echo ' -' >> CHANGES.new
echo >> CHANGES.new
cat CHANGES >> CHANGES.new && mv CHANGES.new CHANGES
$EDITOR CHANGES
#./bootstrap
make dist
cat $T-$V.tar.gz | ssh o2h@web-volki-01-adm 'tar zxf -;cd '$T'-'$V';./configure --prefix=$HOME/opt/'$T';make install;$HOME/start-o2hsrv.sh'