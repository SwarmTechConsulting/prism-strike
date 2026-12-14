# Map preview cards

`<map_id>.jpg` (660 x 460) is the picture on that map's card in the match setup screen (`Maps.preview()` in `scripts/maps/maps.gd`). They are screenshots of the maps themselves, taken with the screenshot flags in the main README, for example:

```sh
godot --path godot -- --map=halo_crescent --view=74,58,74,0,-4,0 --screenshot=halo.png
```

then cropped and scaled. Everything here is made in this repository, so there are no third-party licences to track. A map without a card picture shows a plain card.
