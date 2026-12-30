Reviewed pictures of key screens, 201 pixels wide, compared by `ScreenPictureTests`. One folder per simulator:
its iOS version and screen in pixels, for example `26-2-1178x2556`. The documented `26-2-1178x2556` configuration fails if its references are missing. An unsupported simulator explicitly skips the comparison. CI prefers the documented runtime and device when available; a skip is not visual approval.

They are made-up people from the debug seeds, never real data. To accept a change, look at it first, then run
`sh Scripts/record_screens.sh <simulator id>` and commit the new pictures. GitHub never records.
