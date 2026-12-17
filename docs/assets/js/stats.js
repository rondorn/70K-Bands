(function () {
  var reports = {
    "70k": {
      name: "70K Bands",
      url: "https://dl.dropboxusercontent.com/scl/fi/h7zuv4ka4j2vple5s4ayz/report_dashboard_2027.html?rlkey=m9302p7xkkuuc32i3xler6eka&raw=1"
    },
    mdf: {
      name: "MDF Bands",
      url: "https://dl.dropboxusercontent.com/scl/fi/1bbl55dmiq3qcdsyihvel/report_dashboard_2027.html?rlkey=yt4wdxua6c1pb5042eyylkm84&raw=1"
    },
    mmf: {
      name: "MMF Bands",
      url: "https://dl.dropboxusercontent.com/scl/fi/6899dd6fehw2mg6aikmi8/report_dashboard_2027.html?rlkey=husbx1fm2g8dkv515bpip4h3l&raw=1"
    }
  };

  var frame = document.getElementById("omf-report-frame");
  var status = document.getElementById("omf-report-status");
  var heading = document.getElementById("omf-report-heading");
  if (!frame || !status || !heading) return;

  function selectedId() {
    var id = (location.hash || "#70k").replace("#", "");
    return reports[id] ? id : "70k";
  }

  function load() {
    var report = reports[selectedId()];
    heading.textContent = report.name;
    status.hidden = false;
    status.textContent = "Loading the latest " + report.name + " report…";
    frame.hidden = true;
    frame.removeAttribute("srcdoc");

    fetch(report.url)
      .then(function (response) {
        if (!response.ok) throw new Error(String(response.status));
        return response.text();
      })
      .then(function (html) {
        frame.title = report.name + " app stats";
        frame.srcdoc = html;
        frame.hidden = false;
        status.hidden = true;
      })
      .catch(function () {
        frame.hidden = true;
        status.hidden = false;
        status.textContent = "The " + report.name + " report could not be loaded from Dropbox.";
      });
  }

  window.addEventListener("hashchange", load);
  load();
})();
