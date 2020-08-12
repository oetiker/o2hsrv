#!/bin/sh
cd $HOME
T=o2hsrv
export MOJO_LOG_LEVEL=debug
export MOJO_MODE=production
test -f $T.log && mv $T.log $T.old.log
echo killing $T
test -f $T.pid && kill $(cat $T.pid)
sleep 2
cd opt/$T/bin
echo starting $T
./$T.pl prefork --listen=http://127.0.0.1:39493 --pid-file=$HOME/$T.pid > $HOME/$T.log 2>&1 </dev/null &