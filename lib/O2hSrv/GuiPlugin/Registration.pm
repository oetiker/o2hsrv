package O2hSrv::GuiPlugin::Registration;
use Mojo::Base 'O2hSrv::GuiPlugin::ResetPassword', -signatures;
use CallBackery::Translate qw(trm);
use CallBackery::Exception qw(mkerror);
use Mojo::JSON qw(true false);
use Mojo::Util qw(dumper hmac_sha1_sum md5_sum);
use Time::Piece qw(localtime);
use POSIX qw(strftime);
use Email::MIME;
use Email::Sender::Simple;
use Crypt::ScryptKDF qw(scrypt_hash);
use Carp;

=head1 NAME

O2hSrv::GuiPlugin::Registration - Create a new Account

=head1 SYNOPSIS

 use O2hSrv::GuiPlugin::Registration;

=head1 DESCRIPTION

The Account Creation Form

=cut

=head1 METHODS

All the methods of L<O2hSrv::GuiPlugin::ResetPassword> plus:

=cut

has accountMustExist => 0;

has createActionLabel => sub {
    trm('Create New Account');
};

has partForm => sub ($self) {
    O2hSrv::GuiPlugin::PartForm->new(
        user => $self->user,
        config => {
            type => 'new',
            mode => 'self',
        },
    );
};

trm('Register New Account');

has formCfg => sub ($self) {
    my $form = $self->SUPER::formCfg;
    local $SIG{__DIE__} = \&Carp::confess;
    my $partForm = $self->partForm;
    my $formCfg = $partForm->formCfg;
    $form->[1]{note} = trm('Before starting the enrolment process, you must validate your email address, enter the address and then press the [Request Token] button. Now check in your mailbox for an email with your token and enter this value into the Token field.'),
    $form->[1]{label} = trm('Step 2 - Complete the Enrolment Form');
    $form->[1]{note} = trm('Now you can fill in your enrolment information.');
    my @partForm = map {
        $_->{set}{visibility} = $form->[4]{set}{visibility};
        $_;
    } @{$formCfg};
    splice(@$form,6,0,@partForm);
    return $form;
};

sub createAction ($self,$args) {
    # now all is required ... 
    for (qw(email token pass1 pass2)){
        die mkerror(3893,trm('%1 is required',ucfirst))
            unless $args->{$_};
    }
    my $db = $self->db;
    my %metaInfo;
    $args->{part_email} = delete $args->{email};
    $args->{part_email_validated_ts} = time;
    $args->{part_evnt} = $self->app->evntId;
    $args->{part_hash} = scrypt_hash($args->{pass1});
    $args->{part_create_ts} = time;
    my $fieldMap = { map { 
            "part_".$_ => $args->{"part_".$_} 
        } qw(email email_validated_ts evnt hash given 
        family sex yearofbirth grop relay mailinglist publish
        shirt create_ts shirt_address)
    };
    $self->log->debug(dumper $fieldMap);
    $metaInfo{recId} = $self->db->insert('part',$fieldMap)->last_insert_id;
    return {
        metaInfo => \%metaInfo,
        action => 'dataSaved'
    };
}

1;
__END__

=head1 AUTHOR

S<Tobias Oetiker E<lt>tobi@oetiker.chE<gt>>

=head1 HISTORY

 2020-03-16 oetiker 0.0 first version

=cut
