const { withGradleProperties } = require("@expo/config-plugins");

module.exports = function withReleaseNoMinify(config) {
  return withGradleProperties(config, (config) => {
    for (const key of [
      "android.enableMinifyInReleaseBuilds",
      "android.enableShrinkResourcesInReleaseBuilds",
    ]) {
      const property = config.modResults.find(
        (entry) => entry.type === "property" && entry.key === key,
      );

      if (property) {
        property.value = "false";
      } else {
        config.modResults.push({ type: "property", key, value: "false" });
      }
    }

    return config;
  });
};
