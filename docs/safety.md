English | [简体中文](safety.zh-CN.md)

This guide states the safety boundary for a LiteArm Robot Client deployment. It is written for the on-site operator who powers and tests the robot; it is not a substitute for the robot's hardware manual.

# Safety

## 1. Physical emergency stop

Keep the physical emergency stop within reach during every powered test. The client does not replace it.

The platform software stop, MQTT disconnect, service stop, and process exit are controlled stops, not physical emergency stops. They depend on the network, the host, and the firmware remaining healthy.

## 2. Before enabling the arm

Check all of the following:

- The workspace is clear and no person is inside the arm's reach.
- The physical emergency stop is released and reachable.
- The arm is at a known pose, normally the home pose.
- The payload mass and centre of mass match the fitted end effector. A fitted gripper requires measured values.
- The host, USB cable, and power supply are stable. Losing USB while the arm is enabled trips the firmware watchdog.
- The arm is free of emergency and fault latches. Do not clear a latch without identifying its cause.
- In zero-gravity drag mode, the arm and a fitted gripper become back-drivable after connect. A compliant gripper is still powered with zero torque; keep the emergency stop reachable and support the arm.

## 3. Startup behavior

With `robot.enable_on_startup=true`, the client enables the arm and requests a hold at the current pose before it connects to the platform. The arm becomes energized at this point even though no operation has started.

If the arm is not at a safe pose, stop the service, move the arm to a safe pose while it is disabled, and start again.

With `robot.zero_gravity_on_collection=true`, the platform connect enables the arm and enters firmware ZERO_G. When `robot.gripper_enable_on_connect=false`, a fitted gripper streams zero torque and can be moved by hand; it keeps its fault and over-temperature protection. Do not disable the motor to make the jaws freer.

## 4. Motion acceptance

Run the first motion in a restricted workspace and at low speed:

1. Confirm the emergency stop works before enabling the arm.
2. Verify joint directions with a small, slow move.
3. Confirm the workspace limits and cable routing.
4. Confirm the camera view covers the task area.
5. Record one short episode and review the data before a full session.
6. In the teleoperation record mode, confirm that the bridge reports a valid
   frame and that the recorder reaches `recording` before you move the leader.
7. For remote inference, keep the arm near the training initial pose and watch the first action chunk before allowing a longer run.

**Do not** run the first motion unattended. **Do not** raise `max_arm_delta_rad`, `max_action_age_s`, or speed limits without a safety review.

## 5. Isomorphic teleoperation collection

In the default collection mode, the upstream `litearm-teleop-isomorphic`
process is the only writer of both arms and both grippers. The client is
read-only: it does not open the follower CDC port or a gripper CAN bus, and its
`stop_motion` hook stops only the recorder loop.

- Enable, start, and stop the arms through the upstream GUI. The client does
  not manage the upstream lifecycle.
- **Do not** kill the upstream process to stop a session. That drops the
  firmware hold. Stop teleoperation through the GUI.
- Set the leader payload for the teach pendant and the follower payload for the
  fitted gripper. Measure both; do not copy the leader value to the follower.
- The upstream GUI and the client must use the same physical gripper
  calibration.
- **Do not** start remote inference while the bridge port is listening. The
  client refuses `inference.prepare` with 400 for this reason.
- If the bridge reports a fault, watchdog, or latched stop, stop the upstream
  teleoperation and resolve the cause before restarting the bridge.

## 6. Remote inference

Remote actions are untrusted input. The client validates the schema, feature order, finite values, timestamps, latency, and per-step deltas before dispatch. These local checks are the last line of defense; they do not make an incorrect policy safe.

Collection and remote inference are mutually exclusive. Exactly one control loop may write arm and gripper targets. In the teleoperation record mode, that writer is the upstream teleoperation process; the client only records.

If the arm is not fitted with a gripper, the client dispatches only the seven arm targets. A fixed gripper value used by an eight-dimensional model belongs to the model interface and does not enter robot feedback or training data.

## 7. Emergency response

1. Press the physical emergency stop.
2. Keep people clear of the arm.
3. Stop the service with `litearm stop`.
4. Record the time, the operation, and the arm state.
5. Do not clear the emergency or fault latch until the cause is known.
6. Generate `litearm diag` before restarting if the failure may repeat.

## 8. Operator responsibilities

- Only trained operators may enable and test the robot.
- The operator must remain present during powered tests.
- The operator must confirm payload, pose, and workspace before each session.
- The operator must stop the session when the robot behaves unexpectedly.
