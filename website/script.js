// The screenshot viewer: one device at a time, full size on click.
// The screenshots are made by test/ui/screenshots_test.dart.
(function () {
  "use strict";

  const pages = [
    ["ship_controls", "Ship controls"],
    ["ship_status", "Ship status"],
    ["galaxy_map", "Galaxy map"],
    ["system_map", "System map"],
    ["survey", "Exploration"],
    ["route", "Route"],
    ["mining", "Mining"],
    ["missions", "Missions"],
    ["cargo", "Cargo"],
    ["materials", "Materials"],
    ["earnings", "Earnings"],
    ["pilot_information", "Pilot"],
    ["comms", "Comms"],
  ];

  const shots = document.getElementById("shots");
  const tabs = document.querySelectorAll(".tabs button");
  const lightbox = document.getElementById("lightbox");
  const big = lightbox.querySelector("img");

  function deviceName(device) {
    const tab = document.querySelector('.tabs [data-device="' + device + '"]');
    return tab ? tab.textContent : device;
  }

  function show(device) {
    shots.className = "shots " + device;
    shots.replaceChildren(
      ...pages.map(([page, label]) => {
        const src = "screenshots/" + device + "/" + page + ".png";
        const figure = document.createElement("figure");
        const button = document.createElement("button");
        button.className = "shot";
        button.type = "button";
        button.setAttribute("aria-label", label + ", full size");
        const img = document.createElement("img");
        img.src = src;
        img.alt = label + " (" + deviceName(device) + ")";
        img.loading = "lazy";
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
    tabs.forEach((t) =>
      t.setAttribute("aria-pressed", String(t.dataset.device === device)),
    );
  }

  tabs.forEach((t) => t.addEventListener("click", () => show(t.dataset.device)));
  lightbox.addEventListener("click", () => lightbox.close());
  show("desktop");
})();
