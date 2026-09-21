#!/usr/bin/env perl
use FindBin;
use lib $FindBin::Bin.'/../thirdparty/lib/perl5';
use lib $FindBin::Bin.'/../lib';


use File::Temp qw(tempdir);
use Test::More;
use Test::Mojo;


use_ok 'O2hSrv';

$ENV{O2hSrv_CONFIG} = $FindBin::RealBin."/o2hsrv.yaml";

# keep the config database out of the source tree and have it removed
# again when the test ends
my $tmpDir = tempdir(CLEANUP => 1, TMPDIR => 1);
$ENV{CB_CFG_OVERRIDE_BACKEND_cfg_db} = $tmpDir.'/o2hsrv.db';

my $t = Test::Mojo->new('O2hSrv');

$t->post_ok('/QX-JSON-RPC', json => {
    id => 1,
    service => 'default',
    method => 'ping'
})
  ->status_is(200)
  ->content_type_is('application/json; charset=utf-8')
  ->json_is({id => 1,result => "pong"});

done_testing();
