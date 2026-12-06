/** Standard-Themen und -Kreise, die jeder neue Haushalt bekommt (frei änderbar). */
export const DEFAULT_TOPICS: { name: string; icon: string; color: string }[] = [
  { name: "Sport & Vereine", icon: "figure.run", color: "#34C759" },
  { name: "Urlaub & Reisen", icon: "airplane", color: "#0A84FF" },
  { name: "Ausbildung & Weiterbildung", icon: "graduationcap", color: "#AF52DE" },
  { name: "Haushalt", icon: "house", color: "#FF9F0A" },
  { name: "Finanzen", icon: "eurosign.circle", color: "#30B0C7" },
  { name: "Gesundheit", icon: "heart", color: "#FF375F" },
  { name: "Social Media", icon: "bubble.left.and.bubble.right", color: "#5E5CE6" },
];

export const DEFAULT_CIRCLES: { name: string; icon: string }[] = [
  { name: "Ich", icon: "person" },
  { name: "Paar", icon: "heart.circle" },
  { name: "Familie", icon: "figure.2.and.child.holdinghands" },
  { name: "Freunde", icon: "person.3" },
];
