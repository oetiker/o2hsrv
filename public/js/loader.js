function o2hLoader(url, cssClass, interval) {
    var indexLetter;
    Handlebars.registerHelper('bold_index', function (aString) {
        var first = aString.substr(0, 1);
        if (indexLetter != first) {
            indexLetter = first;
            aString = '<b>' + Handlebars.escapeExpression(first) + '</b>' + Handlebars.escapeExpression(aString.substr(1));
        }
        return new Handlebars.SafeString(aString);
    });
    var work = [];
    var parseDoc = function () {
        document.querySelectorAll('script.' + cssClass).forEach(
            script => {
                let tmpl = Handlebars.compile(script.text, {
                    strict: true
                });
                let el = document.createElement('div');
                script.replaceWith(el)
                work.push([tmpl, el]);
            }
        );
        document.querySelectorAll('div.' + cssClass).forEach(
            el => {
                let tmpl = Handlebars.compile(el.innerHTML, {
                    strict: true
                });
                work.push([tmpl, el]);
            }
        );
    }

    let runPage = function (data) {
        work.forEach(item => {
            item[1].innerHTML = item[0](data)
        });
    };

    let runWhenReady = function (cb) {
        if (document.readyState === 'loading') {
            document.addEventListener('DOMContentLoaded', () => {
                cb()
            });
        }
        else {
            cb()
        }
    };

    let poll = function () {
        let oReq = new XMLHttpRequest();
        var reqListener = function (e) {
            if (oReq.status == 200){
                var data = JSON.parse(oReq.response);
                data['now'] = Date().substring(0,24);
                runPage(data);
            }
        }
        oReq.addEventListener("load", reqListener);
        oReq.open("GET", url);
        oReq.send();
    };
    runWhenReady(()=>{
        parseDoc();
        poll();
        if (interval) {
            window.setInterval(poll, interval);
        }
    });
}
