function o2hLoader(url) {
    var indexLetter;
    Handlebars.registerHelper('bold_index', function (aString) {
        var first = aString.substr(0,1);
        if (indexLetter != first){
            indexLetter = first;
            aString = '<b>' + Handlebars.escapeExpression(first) + '</b>' + Handlebars.escapeExpression(aString.substr(1));
        }
        return new Handlebars.SafeString(aString);
    });

    var runPage = function(data) {
        var tmpl = Handlebars.compile(document.body.innerHTML,{
            strict: true
        });
        document.body.innerHTML = tmpl(data);
        document.querySelectorAll('script.inplace').forEach(
            script => {
                let el = document.createElement('div');
                el.innerHTML=script.text;
                script.replaceWith(el)
            }
        );
    };
    var oReq = new XMLHttpRequest();
    var reqListener = function (e) {
        var data = JSON.parse(oReq.response);
        if (document.readyState === 'loading') {
            document.addEventListener('DOMContentLoaded', () => { runPage(data) });
        }
        else {
            runPage(data);
        }
    }
    oReq.addEventListener("load", reqListener);
    oReq.open("GET", url);
    oReq.send();
}
