import 'package:flutter/material.dart';

class SecondScreeen extends StatefulWidget {
  const SecondScreeen({super.key});

  @override
  State<SecondScreeen> createState() => _SecondScreeenState();
}

class _SecondScreeenState extends State<SecondScreeen> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // appBar: AppBar(
      //   title: const Text('Second Screen'),
      // ),
      body: Center(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            ElevatedButton(onPressed: () {}, child: const Text('Go Back')),
            const SizedBox(width: 20),
            ElevatedButton(
              onPressed: () {},
              child: const Text('Go to Home Screen'),
            ),
          ],
        ),
      ),
    );
  }
}
