# EdgeTX_AuraAFCSGainTuner
Gain Calculator for Flex Innovations Aura AFCS Gyro System

This is a LUA script made for fixed wing model aircraft pilots who configure custom gyro settings on the Flex Innovations Aura AFCS Gyro, and fly with an EdgeTX radio transmitter using a color LCD touchscreen.

Using the Windows Aura Config Tool, the gyro can be configured to have both a master gain adjustment knob / slider, and a per-axis gain adjuster for each axis of flight (Pitch / Roll / Yaw).

I made this script to give myself a convenient way to calculate the "Effective" gyro gain on each axis, given the base gain in the gyro, and the positions of the gain adjustment parameters.

The gain adjustment positions range from (-100 to +100), but in practice, according to the [Flex Innovations Wiki](https://wiki.flexinnovations.com/wiki/Main_Page), this equates to a multiplier between 0x and 2x the base gain.  And with two adjusters, one can give an aircraft a maximum of 4x the base gain value.

But the way I intended to use this is:
1) Fly the plane
2) Adjust master gain and per-axis gyro gain in flight
3) Land the plane
4) Check my new "Effective Gains" calculated by the script
5) Edit my base gains to reflect the new Effective Gains
6) Reset my master gain and per-axis gain adjustment back to 1x
7) Rinse and repeat.

Given that each plane has and its channel arrangements can be configured differently, a config menu lets the user define the channel numbers the gain controls come from.
It also lets the user declare different base gains for each axis (since EdgeTX cannot read Aura gyro settings directly).

The math is simple: Each line multiplies 3 values together (Base gain, master gain, Axis gain) to get the Effective Gain.

The script is intended to work with Radiomaster TX16S Mk2 and Mk3 only.  I have not explored adding compatibility with other EdgeTX Radios, because I don't own any others so I cannot test for compatibility issues.  Additionally, this was tested only on EdgeTX Version 2.10.6 at the time of writing.

# INSTALLATION

1) Copy the LUA script file into your /SCRIPTS/TOOLS/ SD Card folder
2) Make a new empty folder: /SCRIPTS/TOOLS/AuraGain
 - per-model configuration is saved in here.  Without this folder, config values (base gains + channel numbers) will reset each time you exit and relaunch the script.  Config files are matched to each model by model name.  Users are responsible for updating the config file names accordingly when duplicating or renaming models.

<img width="4032" height="3024" alt="IMG_2129" src="https://github.com/user-attachments/assets/e877cf83-8735-4157-a774-db939136a5b1" />

<img width="4032" height="3024" alt="IMG_2130" src="https://github.com/user-attachments/assets/d81f999d-1e26-4011-ae76-809184c851d2" />

The script works with 3 physical buttons:
1) MDL - swap between gain values screen and config screen
2) Scroll Wheel / Enter button - start/stop live readings of gain values ; navigate and change config values
3) RTN - return to gain values screen from config screen ; exit LUA script


# IN PROGRESS ; KNOWN ISSUES

V2 fixes the touch screen button functionality.
