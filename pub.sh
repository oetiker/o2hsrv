#!/bin/sh
 
set -e
V=$(cat VERSION)
echo $V `date +"%Y-%m-%d %H:%M:%S %z"` `git config user.name` '<'`git config user.email`'>' >> CHANGES.new
echo >> CHANGES.new
echo ' -' >> CHANGES.new
echo >> CHANGES.new
cat CHANGES >> CHANGES.new && mv CHANGES.new CHANGES
$EDITOR CHANGES
./bootstrap
make test
make dist
scp *-$V.tar.gz freddie:scratch
ssh freddie 'set -x ;kill $(cat opt/o2hsrv/o2hsrv.pid);cd scratch; tar xf o2hsrv-'$V'.tar.gz; cd o2hsrv-'$V'; make install;cd ~/opt/o2hsrv;(./bin/o2hsrv.pl prefork --listen http://*:38433 --pid-file=o2hsrv.pid </dev/null 2>&1 >o2hsrv.log &)'
