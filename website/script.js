// The screenshot carousel: one device at a time, one screenshot at a time,
// full size on click. Arrows, the dots, swiping and the arrow keys move it.
// The screenshots are made by test/ui/screenshots_test.dart.
(function () {
  "use strict";

  const pages = [
    ["missions", "CMDR · Missions"],
    ["cargo", "Ship · Cargo"],
    ["comms", "Comms · Messages"],
    ["survey", "Activities · Explore"],
    ["galaxy_map", "Nav · Galaxy"],
    ["emergency", "Emergency"],
  ];

  const carousel = document.getElementById("carousel");
  const track = document.getElementById("shots");
  const dots = document.getElementById("dots");
  const tabs = document.querySelectorAll(".tabs button");
  const lightbox = document.getElementById("lightbox");
  const big = lightbox.querySelector("img");
  let current = 0;

  function deviceName(device) {
    const tab = document.querySelector('.tabs [data-device="' + device + '"]');
    return tab ? tab.textContent : device;
  }

  function go(index) {
    current = (index + pages.length) % pages.length;
    track.scrollTo({ left: current * track.clientWidth, behavior: "smooth" });
    mark();
  }

  function mark() {
    dots.querySelectorAll("button").forEach((d, i) =>
      d.setAttribute("aria-current", String(i === current)),
    );
  }

  function show(device) {
    carousel.className = "carousel " + device;
    track.replaceChildren(
      ...pages.map(([page, label], i) => {
        const src = "screenshots/" + device + "/" + page + ".png";
        const figure = document.createElement("figure");
        figure.setAttribute("aria-roledescription", "slide");
        figure.setAttribute("aria-label", i + 1 + " of " + pages.length + ": " + label);
        const button = document.createElement("button");
        button.className = "shot";
        button.type = "button";
        button.setAttribute("aria-label", label + ", full size");
        const img = document.createElement("img");
        img.src = src;
        img.alt = label + " (" + deviceName(device) + ")";
        img.loading = i === 0 ? "eager" : "lazy";
        button.append(img);
        button.addEventListener("click", () => {
          big.src = src;
          big.alt = img.alt;
          lightbox.showModal();
        });
        const caption = document.createElement("figcaption");
        caption.textContent = label;
        figure.append(button, caption);
        return figure;
      }),
    );
    dots.replaceChildren(
      ...pages.map(([, label], i) => {
        const dot = document.createElement("button");
        dot.type = "button";
        dot.setAttribute("aria-label", label);
        dot.addEventListener("click", () => go(i));
        return dot;
      }),
    );
    tabs.forEach((t) =>
      t.setAttribute("aria-pressed", String(t.dataset.device === device)),
    );
    track.scrollLeft = current * track.clientWidth;
    mark();
  }

  // Swiping or scrolling the track: the dot follows.
  let settle;
  track.addEventListener("scroll", () => {
    clearTimeout(settle);
    settle = setTimeout(() => {
      const index = Math.round(track.scrollLeft / track.clientWidth);
      if (index !== current) {
        current = index;
        mark();
      }
    }, 80);
  });
  track.addEventListener("keydown", (e) => {
    if (e.key === "ArrowLeft") go(current - 1);
    else if (e.key === "ArrowRight") go(current + 1);
    else return;
    e.preventDefault();
  });
  carousel.querySelector(".prev").addEventListener("click", () => go(current - 1));
  carousel.querySelector(".next").addEventListener("click", () => go(current + 1));
  window.addEventListener("resize", () => {
    track.scrollLeft = current * track.clientWidth;
  });

  tabs.forEach((t) => t.addEventListener("click", () => show(t.dataset.device)));
  lightbox.addEventListener("click", () => lightbox.close());
  show("desktop");
})();
