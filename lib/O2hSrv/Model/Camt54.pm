package O2hSrv::Model::Camt54;
use Mojo::Base -base,-signatures;
use Mojo::Util qw(dumper);
use Mojo::File qw(path);
use Mojo::DOM;
use CallBackery::Exception qw(mkerror);
use CallBackery::Translate qw(trm);
use Time::Piece;

has input => sub ($self) {
    die "input must be specified"
};

has dom => sub ($self) {
    my $in = $self->input;
    my $xml = ref $in ? $$in : path($in)->slurp;
    Mojo::DOM->new($xml);
};

has transactions => sub ($self) {
    my @ret;
    my $fail = 0;
    $self->dom->find('TxDtls')->each(sub ($tx,$id) {
        my $key = $tx->at('AcctSvcrRef')->text;
        my $amnt = $tx->at('Amt');
        my ($invoId) =
            $tx->at('CdtrRefInf > Ref')->text
            =~ /^0*(\d+)\d$/;
        my $dbtr = $tx->at('Dbtr > Nm') || $tx->at('UltmtDbtr > Nm');
        if (not $amnt or not $key or not $invoId or not $dbtr){
            warn "Failed to parse ".$tx->to_string;
            $fail = 1;
            return;
        }
        push @ret, {
            camt54_xml => $tx->to_string,
            camt54_ref => $key,
            camt54_invo => $invoId,
            camt54_amount => $amnt->text,
            camt54_currency => $amnt->attr('Ccy'),
            camt54_dbtr => $dbtr->text,
            camt54_booking_ts => localtime->strptime($tx->at('RltdDts > AccptncDtTm')->text,"%Y-%m-%dT%H:%M:%S")->epoch,
            camt54_create_ts => time,
        };
    });
    if ($fail){
        die "Stopping because of unexpected xml content\n";
    }
    return \@ret;
};

1;
