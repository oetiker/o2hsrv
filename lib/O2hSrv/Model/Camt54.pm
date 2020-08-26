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
    $self->dom->find('TxDtls')->each(sub ($tx,$id) {
        my $key = $tx->at('AcctSvcrRef')->text;
        my $amnt = $tx->at('Amt');
        my ($invoId) = 
            $tx->at('CdtrRefInf > Ref')->text 
            =~ /^0*(\d+)\d$/;
        push @ret, {
            camt54_xml => $tx->to_string,
            camt54_ref => $tx->at('AcctSvcrRef')->text,
            camt54_invo => $invoId,
            camt54_amount => $amnt->text,
            camt54_currency => $amnt->attr('Ccy'),
            camt54_dbtr => $tx->at('Dbtr > Nm')->text,
            camt54_booking_ts => localtime->strptime($tx->at('RltdDts > AccptncDtTm')->text,"%Y-%m-%dT%H:%M:%S")->epoch,
            camt54_create_ts => time,
        };
    });
    return \@ret;
};

1;