## Decisions

Guard and pounce code own the timing of actual actions. CourseAudio owns continuous movement, air and water transitions, and resets them on body replacement. Form controllers supply the existing support point for surface playback. ImpactAudio selects a material response once per hit. No additional physics query is needed.

Keep the existing body loops. Mix a quiet continuous texture derived from the surface recordings beneath them, fading on contact loss. Replaying whole landing transients at intervals would imply footsteps. Separate the soft guard hit from successful reflection and keep the existing weapon layer on a counter. Audition with the music off before user acceptance.
