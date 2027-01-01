# A busy machine can take longer than the default 100 ms to deliver a message.
ExUnit.start(assert_receive_timeout: 5_000)
