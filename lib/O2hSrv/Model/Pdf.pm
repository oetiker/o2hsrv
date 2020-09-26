package O2hSrv::Model::Pdf;
use Mojo::Base -base,-signatures;
use LaTeX::Driver;
use Mojo::Template;
use Mojo::Util qw(dumper encode);
use CallBackery::Exception qw(mkerror);
use CallBackery::Translate qw(trm);
use LaTeX::Encode;
use Mojo::IOLoop;
use Storable qw(freeze thaw);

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

sub latexEscape ($value) {
    return '' if not defined $value;
    my $ret = latex_encode($value);
    $ret =~ s{\r?\n}{\\\\}g;
    return $ret;
}

sub walk;
sub walk ($in) {
    if (my $r = ref $in) {
        if ($r eq 'HASH'){
            for my $k (keys %$in){
                walk($in->{$k});
            }            
        }
        elsif ($r eq 'ARRAY') {
            for my $v (@$in) {
                walk($v);
            };
        }
        else {
            warn "skipping $r";
        }
    }
    else {
        $_[0] = latexEscape($in)
    }
}

sub getPdf ($self) {
    my $args = $self->args or do {
        $self->log->debug("skipping empty invoice");
        return;
    };
    $args = thaw(freeze($args));
    walk($args); # escape latex
    #$self->log->debug(dumper $args);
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
    $self->log->debug("TEX:".$tex);
    die mkerror(8374,"There was a problem $@");
}

sub getPdf_p ($self) {
    return Mojo::IOLoop->subprocess->run_p(sub {
            return $self->getPdf();
    });
}

sub esrChecksum ($self,$input) {
    my @map = ( 0, 9, 4, 6, 8, 2, 7, 1, 3, 5 );
    my $keep = 0;
    for my $number ($input =~ m/(\d)/g){
        $keep = $map[($keep+$number) % 10 ];
    }
    return ((10 - $keep) % 10);
};
1;