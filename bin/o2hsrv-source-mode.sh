#!/bin/sh
export MOJO_MODE=development
export MOJO_LOG_LEVEL=debug
exec `dirname $0`/o2hsrv.pl prefork --listen 'http://*:3626'
