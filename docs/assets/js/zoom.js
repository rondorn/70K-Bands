(function () {
  var shots = document.querySelectorAll(".omf-shots img, .omf-about img");
  if (!shots.length) return;

  var viewer = document.createElement("div");
  viewer.className = "omf-viewer";
  viewer.hidden = true;
  viewer.innerHTML =
    '<button type="button" class="omf-viewer-close">Close</button>' +
    '<img alt="">' +
    '<p class="omf-viewer-caption"></p>';
  document.body.appendChild(viewer);

  var viewerImg = viewer.querySelector("img");
  var viewerCaption = viewer.querySelector("p");
  var closeButton = viewer.querySelector("button");

  function captionFor(img) {
    var figure = img.closest("figure");
    if (figure) {
      var caption = figure.querySelector("figcaption");
      if (caption) return caption.textContent.replace(/\s+/g, " ").trim();
    }
    return img.alt || "";
  }

  function open(src, caption) {
    viewerImg.src = src;
    viewerImg.alt = caption || "Larger view";
    viewerCaption.textContent = caption;
    viewer.hidden = false;
    closeButton.focus();
  }

  function close() {
    viewer.hidden = true;
    viewerImg.removeAttribute("src");
  }

  closeButton.addEventListener("click", function (event) {
    event.stopPropagation();
    close();
  });

  viewer.addEventListener("click", function (event) {
    if (event.target === viewer) close();
  });

  document.addEventListener("keydown", function (event) {
    if (event.key === "Escape" && !viewer.hidden) close();
  });

  shots.forEach(function (img) {
    var button = document.createElement("button");
    button.type = "button";
    button.className = "omf-zoom";
    var label = img.alt || captionFor(img) || "Screenshot";
    button.setAttribute("aria-label", label + ". View larger");
    img.parentNode.insertBefore(button, img);
    button.appendChild(img);

    button.addEventListener("click", function () {
      open(img.currentSrc || img.src, captionFor(img));
    });
  });
})();
