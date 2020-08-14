package O2hSrv::Controller::TrackTokApi;

use Mojo::Base 'Mojolicious::Controller',-signatures;
use Mojo::Util qw(dumper b64_decode);
use Crypt::Ed25519;
use String::Random qw(random_regex);

sub db ($c) {
    $c->app->database->sql->db;
}

sub register ($self) {
    my $c = $self->openapi->valid_input or return;
    $self->validate or return;
    my $req = $c->req->json;
    my $pk = b64_decode($req->{pubKey});
    my $sign = b64_decode($req->{signature});
    my $nonce = b64_decode($req->{nonce});
    if (Crypt::Ed25519::verify $pk.$nonce, $pk, $sign){
        my $tag = ( $c->db->select('tracktok','tracktok_tag',{
            tracktok_pubkey => $pk
        })->hash // {} )->{tracktok_tag};
        if (not $tag) {
            while (1) {
                $tag = 
                    random_regex('[A-Z23456789]{4}-[A-Z23456789]{4}');
                eval {
                    $c->db->insert('tracktok',{
                        tracktok_tag => $tag,
                        tracktok_pubkey => $pk,
                        tracktok_create_ts => time,
                    });
                };
                last if not $@;
                $self->log->error("oops duplicate token tag: $tag");
            }
        }
        $self->log->debug("Registered $tag");
        return $c->render(openapi => {
            tag => $tag,
            events => []
        });
    }
    else {
        return $c->render(status => 404, openapi => {
            status => 404,
            errors => [{
                message => 'invalid signature'
            }]
        })
    }
}

sub validate ($self) {
    return 1;
}

1;