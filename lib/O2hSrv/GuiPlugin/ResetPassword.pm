package O2hSrv::GuiPlugin::ResetPassword;
use Mojo::Base 'CallBackery::GuiPlugin::AbstractForm', -signatures;
use CallBackery::Translate qw(trm);
use CallBackery::Exception qw(mkerror);
use Mojo::JSON qw(true false);
use Mojo::Util qw(dumper hmac_sha1_sum md5_sum);
use Time::Piece qw(localtime);
use POSIX qw(strftime);
use O2hSrv::Model::Email;
use Crypt::ScryptKDF qw(scrypt_hash);

=head1 NAME

O2hSrv::GuiPlugin::ResetPassword - Reset Password

=head1 SYNOPSIS

 use O2hSrv::GuiPlugin::ResetPassword;

=head1 DESCRIPTION

The Reset Password Form

=cut

has checkAccess => sub ($self) {
    $self->app->evntId ? 1 : 0;
};

has mayAnonymous => sub ($self) {
    $self->app->evntId ? 1 : 0;
};

=head1 METHODS

All the methods of L<CallBackery::GuiPlugin::AbstractForm> plus:

=cut

sub db {
    shift->user->mojoSqlDb;
}

=head2 formCfg

Returns a Configuration Structure for the Booking Entry Form.

=cut

has accountMustExist => 1;

trm('Reset Password');
has formCfg => sub {
    my $self = shift;
    my $args = $self->args // {};
    my $form = $args->{currentFormData} // {};
    my $emailCheck = sub ($inemail,$fieldName=undef,$form={}) {
        my $email = lc($inemail//'');
        $email =~ s/^\s*(\S+)\s*$/$1/;
        $_[0] = $email;
        if ($email and $email !~ /^[^@\s]+@[^@\s]+$/) {
            $self->log->debug("email <$email> is invalid");
            return trm("Invalid email address")
        }
        if ($self->accountMustExist and not $self->db->select('part',undef,{
                    part_email => $email,
                    part_evnt => $self->app->evntId,
                })->hash ) {
            $self->log->debug("email <$email> is unknown");
            return trm("Unknown email address")
        }
        elsif ($self->db->select('part',undef,{
                    part_email => $email,
                    part_evnt => $self->app->evntId,
                })->hash) {
            $self->log->debug("email <$email> is in use");
            return trm("email address in use")
        }

        return;
    };

    my $tokenCheck = sub ($token,$fieldName=undef,$form={}) {
        return trm("Invalid token")
            unless $self->checkToken($form->{email},$token);
        return;
    };

    my $passwordCheck1 = sub ($value='',$fieldName=undef,$form={}) {
        chomp($value);
        my $len = length($value);
        return trm('Passwords must be 8 chars or longer')
            if $len < 8;
        return trm('Passwords < 20 chars must contain upper- and lowercase letters')
            if $len < 20 && not ($value =~ /[a-z]/ and $value =~ /[A-Z]/);
        return trm('Passwords < 16 chars must contain upper- and lowercase letters and numbers')
            if $len < 16 && not ($value =~ /[1-9]/);
        return trm('Passwords < 12 chars must contain upper- and lowercase letters and numbers and special characters')
            if $len < 12 && not ($value =~ /[^ A-Z1-9a-z]/);
        return;
    };
    my $passwordCheck2 = sub ($value,$fieldName=undef,$form={}) {
        return trm('Passwords must match')
            if $value ne $form->{pass1};
        return;
    };
    my $tokenSent = ($form->{email} and $emailCheck->($form->{email})) ? false : true;
    my $tokenOk = $tokenCheck->($form->{token},undef,$form) ? false : true;
    return [
        {
            widget => 'header',
            label => trm('Step 1 - eMail Address Validation'),
            key => 'step1',
            note => trm('Before setting your new password, you must validate your email address, enter the address and then press the [Request Token] button. Now check in your mailbox for an email with your token and enter this value into the Token field.'),
            set => {
                visibility => $tokenOk ? 'excluded' : 'visible'
            }
        },
        {
            widget => 'header',
            label => trm('Step 2 - Set new Password'),
            key => 'step2',
            note => trm('Enter your new password below.'),
            set => {
                visibility => $tokenOk ? 'visible' : 'excluded'
            }
        },
        {
            key => 'email',
            label => trm('Email Address'),
            widget => 'text',
            triggerFormReset => true,
            validator => $emailCheck,
            actionSet => {
                sendToken => {
                    enabled => $tokenOk ? false : true,
                }
            },
            set => {
                nativeContextMenu => true,
                required => true,
                readOnly => $tokenOk,
                placeholder => trm('your@email.address'),
            },
        },
        {
            key => 'token',
            label => trm('Validation Token'),
            widget => 'text',
            triggerFormReset => true,
            set => {
                visibility => $tokenOk ? 'excluded' : 'visible',
                placeholder => trm('the token is in your mailbox'),
                nativeContextMenu => true,
                liveUpdateOnRxMatch => '^\S{9}$'
            },
            validator => $tokenCheck,
            actionSet => {
                setPassword => {
                    enabled => $tokenOk,
                }
            },
        },
        {
            key => 'pass1',
            label => trm('New Password'),
            widget => 'password',
            # note => trm('<a target="_new" href="https://uit.stanford.edu/service/accounts/passwords/quickguide">Standford Password Policy</a>'),
            set => {
                placeholder => trm('type your new password'),
                nativeContextMenu => true,
                visibility => $tokenOk ? 'visible' : 'excluded'
            },

            validator => $passwordCheck1,
        },
        {
            key => 'pass2',
            label => trm('Repeat Password'),
            widget => 'password',
            set => {
                placeholder => trm('repeat the password'),
                nativeContextMenu => true,
                visibility => $tokenOk ? 'visible' : 'excluded'
            },
            validator => $passwordCheck2,
        },
    ];
};

has createActionLabel => sub {
    trm('Set New Password');
};

sub createAction ($self,$args) {
    # now all is required ...
    for (qw(email token pass1 pass2)){
        die mkerror(3893,trm('%1 is required',$_))
            unless $args->{$_};
    }
    eval {
        my $db = $self->db;
        $db->update('part',{
            part_hash => scrypt_hash($args->{pass1})
        },{
            part_email => lc($args->{email}),
            part_evnt => $self->app->evntId,
        });
        die mkerror(3834,trm("Failed to update record"))
                unless $db->query('SELECT changes() AS c')
                    ->hash->{c} == 1;
    };
    if ($@) {
        $self->log->error($@);
        die mkerror(3884,
            trm("Failed to update password for %1",lc($args->{email})));
    }
    return {
        action => 'dataSaved'
    };
}

sub mailer ($self) {
    O2hSrv::Model::Email->new( app=> $self->app, log=>$self->log );
};

has actionCfg => sub {
    my $self = shift;
    my $type = $self->config->{type} // 'add';
    my $handler =

    return [

         {
            label => trm('Request Token'),
            action => 'submit',
            key => 'sendToken',
            actionHandler => sub ($self,$args) {
                $self->mailer->sendMail({
                    to => lc($args->{email}),
                    template => $self->controller->lngTmpl('tokenmail',ext=>'email'),
                    args => {
                        token => $self->getToken(lc($args->{email})),
                        email => lc($args->{email}),
                    }
                });
                return {
                    action => 'showMessage',
                    title => trm('Token sent'),
                    message => trm('The token has been sent to your Mailbox.'),
                };
            }
        },
        {
            label => $self->createActionLabel,
            action => 'submit',
            key => 'setPassword',
            actionHandler => sub ($self,$args) {
                $self->createAction($args);
            }
        }
    ];
};

sub getAllFieldValues {
    my $self = shift;
    my $args = shift;
    return {};
}

sub getToken ($self,$inemail,$slot=sprintf("%04x",int(time / (8*3600)))) {
    my $email = lc($inemail//'');
    $email =~ s/^\s*(\S+)\s*$/$1/;
    return "no-token" unless $email;
    my $token = $slot.'g'.substr(md5_sum($email.$self->app->secrets->[0].$slot),0,4);
    $self->log->debug("Calculated $email -> $token");
    return $token;
}

sub checkToken ($self,$email,$token) {
    return 0 unless $email and $token;
    $self->log->debug("Checking $email<>$token");
    my ($slot,$sum) = split /g/,$token,2;
    return 0 if time - hex($slot)*3600*8 > 2*3600*8;
    return lc($token) eq lc($self->getToken($email,$slot));
}
1;
__END__

=head1 AUTHOR

S<Tobias Oetiker E<lt>tobi@oetiker.chE<gt>>

=head1 HISTORY

 2020-03-16 oetiker 0.0 first version

=cut
