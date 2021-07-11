#!/bin/sh
export MOJO_MODE=development
export MOJO_LOG_LEVEL=debug
export OVERRIDE_TO=tobi+o2htest@oetiker.ch
exec `dirname $0`/o2hsrv.pl prefork --listen 'http://*:36246'
