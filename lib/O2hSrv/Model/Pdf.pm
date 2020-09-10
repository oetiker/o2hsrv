package O2hSrv::Model::Pdf;
use Mojo::Base -base,-signatures;
use LaTeX::Driver;
use Mojo::Template;
use Mojo::Util qw(dumper encode);
use CallBackery::Exception qw(mkerror);
use CallBackery::Translate qw(trm);
use LaTeX::Encode;
use Mojo::IOLoop;

has app => sub {
    die "app property must be set";
};

has log => sub ($self) {
    $self->app->log;
};

has home => sub ($self) {
    $self->app->home;
};

has mt => sub ($self) {
    Mojo::Template->new(
        vars => 1,
    );
};

has template => sub ($self) {
    die "template must be configured";
};

has latex => sub ($self) {
    $self->app->config->cfgHash->{BACKEND}{latex}
};

has args => sub ($self) {
    die "args must be configured";
};

has db => sub ($self) {
    $self->app->database->sql->db;
};

sub getPdf ($self) {
    my $args = $self->args;
    for my $key (keys %$args){
        next unless $args->{$key};
        $args->{$key} = latex_encode($args->{$key});
        $args->{$key} =~ s{\n}{\\\\}g
    }
    my $tex = $self->mt->render_file(
        $self->home->child('templates',$self->template.'.tex.ep'),
    $args);
    $tex=encode('utf-8',$tex);
    my $pdf;
    my $drv = LaTeX::Driver->new(
        paths => {
            lualatex => $self->latex,
        },
        # DEBUG => 1,
        # cleanup => 'none',
        source  => \$tex,
        output  => \$pdf,
        format  => 'pdf(lualatex)',
        texinputs => [$self->home->child('share/tex')],
    );
    my $ok    = eval {
        $drv->run;
    };
    if ($ok) {
        return $pdf;
    }
    $self->log->error($@);
    die mkerror(8374,"There was a problem $@");
}

sub getPdf_p ($self) {
    return Mojo::IOLoop->subprocess->run_p(sub {
            return $self->getPdf();
    });
}

1;