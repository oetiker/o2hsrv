package O2hSrv::Controller::TrackTokApi;

use Mojo::Base 'Mojolicious::Controller',-signatures;
use Mojo::Util qw(dumper);

sub db ($c) {
    $c->app->database->sql->db;
}

sub register ($self) {
    my $c = $self->openapi->valid_input or return;
    $self->validate or return;
    my $req = $c->req->json;
    return $c->render(openapi => {
        tag => 'XKE1-DDC2',
        events => []
    });
}

sub validate ($self) {
    return 1;
}

1;