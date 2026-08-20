package O2hSrv::Controller::Sponsor;

use Mojo::Base 'Mojolicious::Controller',-signatures;
use Mojo::Util qw(dumper b64_encode sha1_bytes);
#use O2hSrv::GuiPlugin::SponsorForm;
use Time::Piece;
use O2hSrv::GuiPlugin::SponsorForm;

sub db ($c) {
    $c->app->database->sql->db;
}

sub sponForm ($self) {
    O2hSrv::GuiPlugin::SponsorForm->new(
        controller => $self,
        app => $self->app,
        log => $self->log
    );
}

sub superTrim ($string) {
    return undef unless defined $string;
    $string =~ s/^\s+//;
    $string =~ s/\s+$//;
    $string =~ s/\s+/ /g;
    return $string;
}

has part => sub ($self) {
    my $pi = $self->param('partId');
    my $ei = $self->app->evntId;
    my $rec = $self->db->query(<<'SQL_END',$pi,$ei)->hash
SELECT
    part_id,
    part_given,
    part_family,
    evnt_name,
    evnt_tag,
    evnt_start_official_ts
FROM part
JOIN evnt ON part_evnt = evnt_id
WHERE part_id = ? AND evnt_id = ?
SQL_END
    or do {
        $self->render(status => 401, text => "participant not found");
        return;
    };
    $rec->{evnt_date} = localtime(delete $rec->{evnt_start_official_ts})
        ->strftime('%d.%m.%Y');
    $self->stash(%$rec,spon_error=>'',spon_email=>'');
    return $rec;
};


sub goForm ($self) {
    #$self->openapi->valid_input or return;
    # CORS: this is a public form, so reflect the requesting origin and let
    # it be fetched/embedded cross-origin. Handle the preflight here too.
    if (my $origin = $self->req->headers->origin) {
        my $h = $self->res->headers;
        $h->access_control_allow_origin($origin);
        $h->append(Vary => 'Origin');
        $h->header('Access-Control-Allow-Credentials' => 'true');
        $h->header('Access-Control-Allow-Methods' => 'GET, OPTIONS');
        $h->header('Access-Control-Allow-Headers' =>
            $self->req->headers->header('Access-Control-Request-Headers') // '*');
        $h->header('Access-Control-Max-Age' => 1800);
    }
    return $self->render(data => '', status => 204)
        if $self->req->method eq 'OPTIONS';
    my $rec = $self->part or return;
    $self->log->debug(dumper $rec);
    my $base = $self->app->config->cfgHash->{BACKEND}{base_url};
    $base =~ s|.*?//.+?/|/|;
    $self->stash(
        step2 => $base.
            '/REST/v1/go/'.$rec->{part_id},
    );
    return  $self->render(
        status=>200,
        template => $self->lngTmpl('sponsorNew')
    );
}

sub goEmail ($self) {
    $self->openapi->valid_input or return;
    # my $v = $self->validation;
    # return $self->render(text => 'Bad CSRF token!', status => 403)
    #     if $v->csrf_protect->has_error('csrf_token');
    my $part = $self->part or return;
    my $email = lc superTrim($self->param('spon_email'));
    if (not $email or $email !~ /^[a-zA-Z0-9.!#$%&'*+\/=?^_`{|}~-]+\@[a-z0-9-]+(?:\.[a-z0-9-]+)*$/) {
        $self->stash(
            spon_email => $email,
            spon_error => 'Gueltige eMail notwendig',
            step2 => "",
        );
        return $self->render(
            status=>200,
            template => $self->lngTmpl('sponsorNew')
        );
    }
    my $spon_id = $self->db->insert('spon',{
        spon_name => '',
        spon_email => $email,
        spon_part => $part->{part_id},
        spon_lang => $self->userLang,
        spon_created_ts => time
    })->last_insert_id;
    $self->sponForm->sendVerificationMail($spon_id);
    return $self->render(
            status=>200,
            template => $self->lngTmpl('sponsorNewMailSent')
        );
}

sub update ($self) {
    $self->openapi->valid_input or return;
    my $spon_id = $self->validate or return;

    my $v = $self->validation;
    return $self->render(text => 'Bad CSRF token!', status => 403)
    if $v->csrf_protect->has_error('csrf_token');
    my $data = {
        map {
            "spon_".$_ => $self->param("spon_".$_)
        } qw(name pkm fix mailinglist postaladdress)
    };
    $data->{spon_name} = superTrim($data->{spon_name});
    for (qw(postaladdress)) {
        $data->{"spon_".$_} =~ s/^\s+//g;
        $data->{"spon_".$_} =~ s/\s+$//g;
        $data->{"spon_".$_} =~ s/\s*\r?\n\s*/\n/g;
        $data->{"spon_".$_} =~ s/\n\n+/\n/g;
    }
    
    $data->{spon_mailinglist} = $data->{spon_mailinglist} ? 1 : 0;
    
    for my $f (qw(pkm fix)){
        $data->{"spon_$f"} =~ s/\s+//g;
        $data->{"spon_$f"} =~ s/[oO]/0/g;
        $data->{"spon_$f"} =~ s/l/1/g;
        $data->{"spon_$f"} =~ s/,/./;
        $data->{"spon_$f"} =~ s/\.-*$/.0/;
        $data->{"spon_$f"} =~ s/^-+\./0./;
        $data->{"spon_$f"} = 0.0 + $data->{"spon_$f"};
    }

    $self->db->update('spon',$data, {
        spon_id => $spon_id
    });
    $self->form;
}

sub form ($self) {
    $self->openapi->valid_input or return;
    my $spon_id = $self->validate or return;
    my $rec = $self->db->query(<<'SQL_END',$spon_id)->hash;
SELECT
    spon_name,
    spon_email,
    spon_postaladdress,
    spon_invo,
    spon_mailinglist,
    transport_name,
    evnt_name,
    evnt_url,
    evnt_start_official_ts,
    pp.part_given || ' ' || pp.part_family AS part_name,
    spon_fix, spon_pkm, transport_name,
    pp.part_email AS part_email,
    pe.part_email AS enro_email,
    pp.part_sex
FROM spon
JOIN part AS pp ON spon_part = pp.part_id
JOIN evnt ON pp.part_evnt = evnt_id
LEFT JOIN part AS pe ON pp.part_enroller = pe.part_id
LEFT JOIN transport ON pp.part_transport = transport_id
WHERE spon_id = ?
SQL_END
    if ($rec->{spon_invo}) {
        return $self->render(text=>"Invoice $rec->{spon_invo} has already beeen sent");
    }
    $rec->{evnt_date} = localtime($rec->{evnt_start_official_ts})
        ->strftime('%d.%m.%Y');
    $self->stash(%$rec);
    if ($self->param('decision') eq 'no') {
        $self->db->update('spon',{
            spon_refused_ts => time,
            spon_confirmed_ts => undef,
        },{
            spon_id => $spon_id
        });
        $self->sendSponsorStatus($spon_id);
        return $self->render(
            status=>200,
            template => $self->lngTmpl('sponsorRefusal'),
        );
    }
    $self->db->update('spon',{
            spon_confirmed_ts => time,
            spon_refused_ts => undef,
        },{
            spon_id => $spon_id
        });
    if ($self->req->method eq 'POST') {
        $self->sendSponsorStatus($spon_id);
    }
    return $self->render(
        status=>200,
        template => $self->req->method eq 'GET'
         ? $self->lngTmpl('sponsorConfirmationForm') : $self->lngTmpl('sponsorConfirmationStatic')
    );
}

sub validate ($self) {
    my $spon_id = $self->param('sponId');
    my $check = $self->param('checkSum');
    my $sha = b64_encode(sha1_bytes(
            $self->app->secrets->[0].$spon_id
        ),'');
    $sha =~ s{[^A-Za-z0-9]}{}g;
    if ( $check ne $sha ){
        return $self->render(
            status => 401,
            openapi => 'access denied',
        );
    }
    return $spon_id;
}

sub sendSponsorStatus ($self,$spon_id) {
    my $spon = $self->db->select(\'spon join part on spon_part = part_id join evnt ON part_evnt = evnt_id','*',{
        spon_id => $spon_id
    })->hash;
    if ($spon->{part_email}) {
        $self->sponForm->mailer($spon)->sendMail({
            to => $spon->{part_email},
            template => $self->lngTmpl('partspon',
                ext=>'email',lng=>'de'
            ),
            args => $spon
         });
    }
    my $data = $self->db->select(\'spon join part on spon_part = part_id join evnt on part_evnt = evnt_id left join transport on part_transport = transport_id','spon.*,evnt.*,part_given,part_family,part_id',{
        spon_email => $spon->{spon_email},
        part_evnt => $spon->{part_evnt},
        -or => [
            spon_fix => { '!=' => undef},
            spon_pkm => { '!=' => undef},
        ]
    })->hashes->to_array;
    for my $row (@$data) {
        for my $key (keys %$row) {
            next unless $key =~ /_ts$/ and $row->{$key};
            $row->{$key} = localtime($row->{$key})->strftime("%d.%m.%Y %H:%M");
        }
        $row->{href} = $self->app->config->cfgHash->{BACKEND}{base_url}
        . "/REST/v1/sc/$row->{spon_id}/"
        . $self->sponForm->sponToken($row->{spon_id});
    }
    if ($data->[0]){
      $self->sponForm->mailer($data->[0])->sendMail({
        to => $spon->{spon_email},
        template => $self->lngTmpl('sponstatus',
            ext=>'email',lng=>$data->[0]{spon_lang}
        ),
        args => {
            spon => $data,
            evnt => $self->db->select('evnt',undef,{
                evnt_id => $self->app->evntId
            })->hash,
        }
      });
    }
}
1;
